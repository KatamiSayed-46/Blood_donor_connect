const express = require('express');
const db = require('../../core/db');
const { requireAuth } = require('../../core/auth');
const { notify, emitToRoom } = require('../../core/realtime');
const { rankDonors, priorityFor } = require('../../core/matching');
const { timeLeftText, bnDigits } = require('../../core/helpers');

const router = express.Router();

// Group sizes: Group A = 5 closest/best, Group B = next 10, Group C = next 20.
const GROUP_SIZES = [5, 10, 20];
const WAIT_MS = Number(process.env.CHAIN_WAIT_MS || 10 * 60 * 1000); // 10 minutes (set CHAIN_WAIT_MS=20000 for demos)
const timers = new Map();

const label = (n) => String.fromCharCode(64 + n);

async function notifyGroup(request, group, groupNo) {
  const prio = priorityFor(request);
  for (const d of group) {
    await db.query(
      'INSERT IGNORE INTO request_matches (request_id,donor_id,group_no,score,eta_minutes,notified_at) VALUES (?,?,?,?,?,NOW())',
      [request.request_id, d.donor_id, groupNo, d.score, d.eta_minutes]
    );
    const g = request.blood_group;
    const where = d.eta_minutes != null ? `, about ${d.eta_minutes} min away` : '';
    const whereBn = d.eta_minutes != null ? `, প্রায় ${bnDigits(d.eta_minutes)} মিনিট দূরে` : '';
    const [title, titleBn] =
      prio === 'critical'
        ? [`CRITICAL: ${g} blood needed`, `অতি জরুরি: ${g} রক্ত প্রয়োজন`]
        : prio === 'urgent'
          ? [`URGENT: ${g} blood needed`, `জরুরি: ${g} রক্ত প্রয়োজন`]
          : [`${g} blood request`, `${g} রক্তের অনুরোধ`];
    await notify(d.user_id, {
      type: 'emergency_request',
      priority: prio,
      title,
      titleBn,
      body: `${request.hospital}${where}. Needed within ${timeLeftText(request.required_at)}.`,
      bodyBn: `${request.hospital}${whereBn}। ${timeLeftText(request.required_at, 'bn')}-এর মধ্যে প্রয়োজন।`,
      refId: request.request_id,
    });
    // SMS fallback for critical requests (mock gateway: logged)
    if (prio === 'critical')
      await notify(d.user_id, {
        type: 'emergency_request',
        priority: prio,
        channel: 'sms',
        title: `URGENT: ${request.blood_group} blood required at ${request.hospital}`,
        body: 'Open Blood Donor Connect to respond.',
        refId: request.request_id,
      });
  }
}

async function step(requestId, groupNo) {
  timers.delete(requestId);
  const [[request]] = await db.query('SELECT * FROM blood_requests WHERE request_id=?', [requestId]);
  if (!request || ['CANCELLED', 'REQUEST_COMPLETED', 'DONATION_COMPLETED'].includes(request.status)) return;
  const [[{ secured }]] = await db.query(
    "SELECT COUNT(*) secured FROM request_matches WHERE request_id=? AND response='accepted'",
    [requestId]
  );
  if (secured >= request.units) return; // enough donors: remaining notifications stop

  // Non-responders of the previous group are skipped
  await db.query("UPDATE request_matches SET response='skipped' WHERE request_id=? AND response='pending'", [
    requestId,
  ]);
  if (groupNo > GROUP_SIZES.length) {
    emitToRoom(`request:${requestId}`, 'chain:update', { request_id: requestId, state: 'exhausted' });
    return notify(request.requester_id, {
      type: 'chain',
      title: 'All donor groups contacted',
      titleBn: 'সব ডোনার গ্রুপকে জানানো হয়েছে',
      body: 'No more matching donors available right now. Try sharing your request.',
      bodyBn: 'এই মুহূর্তে আর কোনো মিলে যাওয়া ডোনার নেই। অনুরোধটি শেয়ার করে দেখুন।',
      refId: requestId,
    });
  }
  const [already] = await db.query('SELECT donor_id FROM request_matches WHERE request_id=?', [requestId]);
  const ranked = await rankDonors(request, {
    exclude: already.map((a) => a.donor_id),
    limit: GROUP_SIZES[groupNo - 1],
  });
  if (!ranked.length) return step(requestId, groupNo + 1);

  await db.query("UPDATE blood_requests SET status=IF(status='OPEN','MATCHING',status) WHERE request_id=?", [
    requestId,
  ]);
  await notifyGroup(request, ranked, groupNo);
  emitToRoom(`request:${requestId}`, 'chain:update', {
    request_id: requestId,
    state: 'notified',
    group: label(groupNo),
    donors: ranked.length,
    next_in_seconds: WAIT_MS / 1000,
  });
  await notify(request.requester_id, {
    type: 'chain',
    title: `Group ${label(groupNo)} notified`,
    titleBn: `গ্রুপ ${label(groupNo)}-কে জানানো হয়েছে`,
    body: `${ranked.length} donor(s) contacted. Next group in ${Math.round(WAIT_MS / 60000)} min if nobody responds.`,
    bodyBn: `${bnDigits(ranked.length)} জন ডোনারকে জানানো হয়েছে। কেউ সাড়া না দিলে ${bnDigits(Math.round(WAIT_MS / 60000))} মিনিট পর পরের গ্রুপকে জানানো হবে।`,
    refId: requestId,
  });
  timers.set(
    requestId,
    setTimeout(() => step(requestId, groupNo + 1).catch(console.error), WAIT_MS)
  );
}

function startChain(requestId) {
  if (timers.has(requestId)) return false;
  step(requestId, 1).catch(console.error);
  return true;
}

router.post('/:id/start', requireAuth, async (req, res) => {
  const [[r]] = await db.query('SELECT requester_id FROM blood_requests WHERE request_id=?', [req.params.id]);
  if (!r || (r.requester_id !== req.user.id && req.user.role !== 'admin'))
    return res.status(404).json({ error: 'Request not found' });
  res.json({ started: startChain(Number(req.params.id)) });
});

router.post('/:id/stop', requireAuth, async (req, res) => {
  const id = Number(req.params.id);
  clearTimeout(timers.get(id));
  timers.delete(id);
  await db.query("UPDATE request_matches SET response='skipped' WHERE request_id=? AND response='pending'", [id]);
  res.json({ ok: true });
});

router.get('/:id', requireAuth, async (req, res) => {
  const [rows] = await db.query(
    `SELECT m.group_no, COUNT(*) notified, SUM(m.response='accepted') accepted, SUM(m.response='declined') declined,
            SUM(m.response='pending') pending, SUM(m.response='skipped') skipped, MIN(m.notified_at) notified_at
       FROM request_matches m WHERE m.request_id=? AND m.group_no>0 GROUP BY m.group_no ORDER BY m.group_no`,
    [req.params.id]
  );
  res.json({
    running: timers.has(Number(req.params.id)),
    wait_seconds: WAIT_MS / 1000,
    groups: rows.map((g) => ({ group: label(g.group_no), ...g })),
  });
});

module.exports = {
  flag: 'emergencyChain',
  path: 'chain',
  router,
  startChain,
  // Urgent/critical requests start the chain automatically
  init: (app) => {
    app.on('request:created', (r) => r.urgency !== 'normal' && startChain(r.request_id));
    // Enough donors accepted: stop the chain right away instead of waiting for the next group's timer
    app.on('request:accepted', ({ request_id, secured, needed }) => {
      if (secured < needed || !timers.has(request_id)) return;
      clearTimeout(timers.get(request_id));
      timers.delete(request_id);
      emitToRoom(`request:${request_id}`, 'chain:update', { request_id, state: 'completed' });
    });
  },
};
