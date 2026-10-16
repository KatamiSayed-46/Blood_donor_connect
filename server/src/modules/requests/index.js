const express = require('express');
const db = require('../../core/db');
const { requireAuth, requireAdmin, paging } = require('../../core/auth');
const { GROUPS, RARE, parseUtc, donorGroupsFor, timeLeftText, bnDigits } = require('../../core/helpers');
const { priorityFor } = require('../../core/matching');
const { loadFlags } = require('../../core/modules');
const { notify, emitToUser, emitToRoom } = require('../../core/realtime');

const router = express.Router();

// Allowed status transitions (requester side unless noted)
const NEXT = {
  OPEN: ['MATCHING', 'DONOR_ACCEPTED', 'CANCELLED'],
  MATCHING: ['DONOR_ACCEPTED', 'CANCELLED'],
  DONOR_ACCEPTED: ['DONOR_ON_WAY', 'CANCELLED', 'MATCHING'],
  DONOR_ON_WAY: ['DONATION_COMPLETED', 'CANCELLED'],
  DONATION_COMPLETED: ['REQUEST_COMPLETED'],
  REQUEST_COMPLETED: [],
  CANCELLED: [],
};

const SELECT = `SELECT r.*, u.name requester_name, u.username requester_username, u.phone_verified requester_phone_verified
                  FROM blood_requests r JOIN users u ON u.user_id=r.requester_id`;

async function setStatus(requestId, status, userId) {
  await db.query('UPDATE blood_requests SET status=? WHERE request_id=?', [status, requestId]);
  await db.query('INSERT INTO request_status_history (request_id,status,changed_by) VALUES (?,?,?)', [
    requestId,
    status,
    userId,
  ]);
  emitToRoom(`request:${requestId}`, 'request:status', { request_id: requestId, status });
}

// Verified if the requester's phone is verified AND there is supporting evidence; admin can also verify.
function autoVerification(user, body) {
  return user.phone_verified && (body.attachment_url || body.contact_phone) ? 'verified' : 'unverified';
}

// Duplicate/fake request detection: weighted similarity against recent requests
async function findDuplicates({ blood_group, hospital, district, units, required_at, requester_id }) {
  const [rows] = await db.query(
    `SELECT request_id,requester_id,blood_group,hospital,district,units,required_at,created_at
       FROM blood_requests
      WHERE status NOT IN ('CANCELLED','REQUEST_COMPLETED') AND blood_group=? AND created_at>=DATE_SUB(NOW(), INTERVAL 24 HOUR)`,
    [blood_group]
  );
  const norm = (s) =>
    String(s || '')
      .toLowerCase()
      .replace(/[^a-z0-9 ]/g, '')
      .trim();
  const reqTime = parseUtc(required_at)?.getTime() ?? 0;
  return rows
    .map((r) => {
      let score = 30; // same blood group
      if (norm(r.hospital) === norm(hospital)) score += 35;
      else if (norm(r.hospital).includes(norm(hospital)) || norm(hospital).includes(norm(r.hospital))) score += 20;
      if (norm(r.district) === norm(district)) score += 10;
      if (Math.abs((parseUtc(r.required_at)?.getTime() ?? 0) - reqTime) <= 6 * 3600e3) score += 10;
      if (Number(r.units) === Number(units)) score += 5;
      if (r.requester_id === requester_id) score += 10;
      return { ...r, similarity: Math.min(100, score) };
    })
    .filter((r) => r.similarity >= 75)
    .sort((a, b) => b.similarity - a.similarity);
}

function validate(b, { requireFuture = false } = {}) {
  if (!GROUPS.includes(b.blood_group)) return 'Valid blood group required';
  if (!b.patient_name || !b.hospital || !b.district || !b.required_at)
    return 'Patient, hospital, district and required date/time are needed';
  if (!(Number(b.units) >= 1 && Number(b.units) <= 10)) return 'Units must be between 1 and 10';
  const when = parseUtc(b.required_at);
  if (!when) return 'Invalid date/time';
  if (requireFuture && when.getTime() < Date.now() - 5 * 60e3) return 'Required time must be in the future';
  return null;
}

router.post('/check-duplicate', requireAuth, async (req, res) => {
  const err = validate(req.body);
  if (err) return res.status(400).json({ error: err });
  const dups = await findDuplicates({ ...req.body, requester_id: req.user.id });
  res.json({ possible_duplicate: dups.length > 0, matches: dups });
});

router.post('/', requireAuth, async (req, res) => {
  const b = req.body;
  const err = validate(b, { requireFuture: true });
  if (err) return res.status(400).json({ error: err });
  const [[user]] = await db.query('SELECT phone_verified FROM users WHERE user_id=?', [req.user.id]);
  const dups = await findDuplicates({ ...b, requester_id: req.user.id });
  const [r] = await db.query(
    `INSERT INTO blood_requests (requester_id,patient_name,blood_group,units,hospital,district,latitude,longitude,required_at,urgency,details,attachment_url,contact_phone,verification,is_possible_duplicate)
     VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)`,
    [
      req.user.id,
      b.patient_name,
      b.blood_group,
      b.units || 1,
      b.hospital,
      b.district,
      b.latitude ?? null,
      b.longitude ?? null,
      b.required_at,
      ['normal', 'urgent', 'critical'].includes(b.urgency) ? b.urgency : 'normal',
      b.details || null,
      b.attachment_url || null,
      b.contact_phone || null,
      autoVerification(user, b),
      dups.length ? 1 : 0,
    ]
  );
  await db.query('INSERT INTO request_status_history (request_id,status,changed_by) VALUES (?,?,?)', [
    r.insertId,
    'OPEN',
    req.user.id,
  ]);
  const [[row]] = await db.query(`${SELECT} WHERE r.request_id=?`, [r.insertId]);
  req.app.emit('request:created', row); // emergency chain / matching modules listen to this
  // Urgent requests are handled by the emergency chain; everything else goes to nearby donors now.
  if (row.urgency === 'normal' || !loadFlags().emergencyChain) notifyNearbyDonors(row).catch(console.error);
  res.status(201).json({ ...row, duplicates: dups });
});

// New request: tell available, compatible donors in the same district (and rare-group donors anywhere).
async function notifyNearbyDonors(request) {
  const groups = donorGroupsFor(request.blood_group);
  const rare = RARE.includes(request.blood_group) ? 1 : 0;
  const [donors] = await db.query(
    `SELECT d.user_id FROM donor_profiles d JOIN users u ON u.user_id=d.user_id
      WHERE d.blood_group IN (?) AND d.is_available=1 AND u.is_suspended=0 AND d.user_id<>?
        AND (d.district=? OR (? AND d.is_rare_network=1))
      LIMIT 50`,
    [groups, request.requester_id, request.district, rare]
  );
  const g = request.blood_group;
  for (const d of donors) {
    await notify(d.user_id, {
      type: 'new_request',
      priority: priorityFor(request),
      title: `New ${g} blood request in ${request.district}`,
      titleBn: `আপনার এলাকায় নতুন ${g} রক্তের অনুরোধ`,
      body: `${request.hospital}. Needed within ${timeLeftText(request.required_at)}.`,
      bodyBn: `${request.hospital}। ${timeLeftText(request.required_at, 'bn')}-এর মধ্যে প্রয়োজন।`,
      refId: request.request_id,
    });
  }
}

const STATUS_TEXT = {
  MATCHING: ['Finding donors', 'ডোনার খোঁজা হচ্ছে'],
  DONOR_ACCEPTED: ['Donor accepted', 'ডোনার রাজি হয়েছেন'],
  DONOR_ON_WAY: ['Donor is on the way', 'ডোনার রওনা দিয়েছেন'],
  DONATION_COMPLETED: ['Donation completed', 'রক্তদান সম্পন্ন হয়েছে'],
  REQUEST_COMPLETED: ['Request completed', 'অনুরোধটি সম্পন্ন হয়েছে'],
  CANCELLED: ['Request cancelled', 'অনুরোধটি বাতিল করা হয়েছে'],
};

// Status changes go to every donor who accepted the request.
async function notifyAcceptedDonors(request, status) {
  const [rows] = await db.query(
    `SELECT d.user_id FROM request_matches m JOIN donor_profiles d ON d.donor_id=m.donor_id
      WHERE m.request_id=? AND m.response='accepted'`,
    [request.request_id]
  );
  const [en, bn] = STATUS_TEXT[status] || [status, status];
  for (const x of rows) {
    await notify(x.user_id, {
      type: 'request_update',
      title: `Request update: ${en}`,
      titleBn: `অনুরোধের আপডেট: ${bn}`,
      body: `${request.blood_group} at ${request.hospital}`,
      bodyBn: `${request.hospital}-এ ${request.blood_group} রক্ত`,
      refId: request.request_id,
    });
  }
}

// GET /api/requests?status=OPEN&bloodGroup=O+&district=&urgency=&page=&limit=
router.get('/', requireAuth, async (req, res) => {
  const { page, limit, offset } = paging(req);
  const q = req.query;
  const where = [];
  const params = [];
  if (q.status) {
    where.push('r.status=?');
    params.push(q.status);
  } else where.push("r.status IN ('OPEN','MATCHING','DONOR_ACCEPTED','DONOR_ON_WAY')");
  if (q.bloodGroup) {
    where.push('r.blood_group=?');
    params.push(q.bloodGroup);
  }
  if (q.district) {
    where.push('r.district=?');
    params.push(q.district);
  }
  if (q.urgency) {
    where.push('r.urgency=?');
    params.push(q.urgency);
  }
  if (q.verifiedOnly === '1') where.push("r.verification='verified'");
  const w = `WHERE ${where.join(' AND ')}`;
  const [[{ total }]] = await db.query(`SELECT COUNT(*) total FROM blood_requests r ${w}`, params);
  const [rows] = await db.query(
    `${SELECT} ${w} ORDER BY FIELD(r.urgency,'critical','urgent','normal'), r.required_at ASC LIMIT ? OFFSET ?`,
    [...params, limit, offset]
  );
  res.json({ page, limit, total, pages: Math.ceil(total / limit), data: rows });
});

router.get('/mine', requireAuth, async (req, res) => {
  const { page, limit, offset } = paging(req);
  const [[{ total }]] = await db.query('SELECT COUNT(*) total FROM blood_requests WHERE requester_id=?', [req.user.id]);
  const [rows] = await db.query(`${SELECT} WHERE r.requester_id=? ORDER BY r.created_at DESC LIMIT ? OFFSET ?`, [
    req.user.id,
    limit,
    offset,
  ]);
  res.json({ page, limit, total, pages: Math.ceil(total / limit), data: rows });
});

// Requests this donor was notified about / responded to
// Requests relevant to me as a donor: ones I was contacted about or accepted, plus open requests
// in my district that my blood group can serve.
router.get('/for-me', requireAuth, async (req, res) => {
  const [[me]] = await db.query('SELECT donor_id, blood_group, district FROM donor_profiles WHERE user_id=?', [
    req.user.id,
  ]);
  if (!me) return res.json([]);
  const canServe = GROUPS.filter((g) => donorGroupsFor(g).includes(me.blood_group));
  const [rows] = await db.query(
    `${SELECT}
      WHERE r.requester_id<>? AND r.status IN ('OPEN','MATCHING','DONOR_ACCEPTED','DONOR_ON_WAY')
        AND (
          r.request_id IN (SELECT request_id FROM request_matches WHERE donor_id=? AND response IN ('pending','accepted'))
          OR (r.district=? AND r.blood_group IN (?) AND r.units_secured < r.units)
        )
      ORDER BY FIELD(r.urgency,'critical','urgent','normal'), r.required_at ASC LIMIT 50`,
    [req.user.id, me.donor_id, me.district, canServe]
  );
  res.json(rows);
});

router.get('/:id', requireAuth, async (req, res) => {
  const [[row]] = await db.query(`${SELECT} WHERE r.request_id=?`, [req.params.id]);
  if (!row) return res.status(404).json({ error: 'Request not found' });
  const [history] = await db.query(
    'SELECT status,changed_at FROM request_status_history WHERE request_id=? ORDER BY history_id',
    [row.request_id]
  );
  const [donors] = await db.query(
    `SELECT m.group_no,m.response,m.eta_minutes,d.donor_id,u.user_id,u.name,d.blood_group
       FROM request_matches m JOIN donor_profiles d ON d.donor_id=m.donor_id JOIN users u ON u.user_id=d.user_id
      WHERE m.request_id=? AND m.response='accepted'`,
    [row.request_id]
  );
  res.json({
    ...row,
    history,
    accepted_donors: donors,
    seconds_remaining: Math.max(0, Math.floor((parseUtc(row.required_at) - Date.now()) / 1000)),
  });
});

router.put('/:id', requireAuth, async (req, res) => {
  const [[row]] = await db.query('SELECT * FROM blood_requests WHERE request_id=?', [req.params.id]);
  if (!row || row.requester_id !== req.user.id) return res.status(404).json({ error: 'Request not found' });
  if (['REQUEST_COMPLETED', 'CANCELLED'].includes(row.status))
    return res.status(400).json({ error: 'Request is closed' });
  const b = { ...row, ...req.body };
  const err = validate(b);
  if (err) return res.status(400).json({ error: err });
  await db.query(
    `UPDATE blood_requests SET patient_name=?,blood_group=?,units=?,hospital=?,district=?,latitude=?,longitude=?,required_at=?,urgency=?,details=?,attachment_url=?,contact_phone=? WHERE request_id=?`,
    [
      b.patient_name,
      b.blood_group,
      b.units,
      b.hospital,
      b.district,
      b.latitude,
      b.longitude,
      b.required_at,
      b.urgency,
      b.details,
      b.attachment_url,
      b.contact_phone,
      row.request_id,
    ]
  );
  const [[out]] = await db.query(`${SELECT} WHERE r.request_id=?`, [row.request_id]);
  res.json(out);
});

// Requester moves the request through its lifecycle
router.post('/:id/status', requireAuth, async (req, res) => {
  const [[row]] = await db.query('SELECT * FROM blood_requests WHERE request_id=?', [req.params.id]);
  if (!row || row.requester_id !== req.user.id) return res.status(404).json({ error: 'Request not found' });
  const { status } = req.body;
  if (!NEXT[row.status]?.includes(status))
    return res.status(400).json({ error: `Cannot go from ${row.status} to ${status}` });
  await setStatus(row.request_id, status, req.user.id);
  await notifyAcceptedDonors(row, status);
  res.json({ ok: true, status });
});

router.delete('/:id', requireAuth, async (req, res) => {
  const [[row]] = await db.query('SELECT * FROM blood_requests WHERE request_id=?', [req.params.id]);
  if (!row || (row.requester_id !== req.user.id && req.user.role !== 'admin'))
    return res.status(404).json({ error: 'Request not found' });
  if (row.status === 'CANCELLED') return res.json({ ok: true });
  await setStatus(row.request_id, 'CANCELLED', req.user.id);
  await notifyAcceptedDonors(row, 'CANCELLED');
  res.json({ ok: true });
});

// Donor accepts / declines
async function respond(req, res, response) {
  const [[row]] = await db.query('SELECT * FROM blood_requests WHERE request_id=?', [req.params.id]);
  if (!row) return res.status(404).json({ error: 'Request not found' });
  if (['REQUEST_COMPLETED', 'CANCELLED', 'DONATION_COMPLETED'].includes(row.status))
    return res.status(400).json({ error: 'Request is closed' });
  const [[donor]] = await db.query(
    'SELECT d.donor_id,u.name FROM donor_profiles d JOIN users u ON u.user_id=d.user_id WHERE d.user_id=?',
    [req.user.id]
  );
  if (!donor) return res.status(400).json({ error: 'Create a donor profile first' });
  if (row.requester_id === req.user.id)
    return res.status(400).json({ error: 'You cannot respond to your own request' });

  await db.query(
    `INSERT INTO request_matches (request_id,donor_id,group_no,notified_at,responded_at,response)
     VALUES (?,?,0,NOW(),NOW(),?) ON DUPLICATE KEY UPDATE responded_at=NOW(), response=VALUES(response)`,
    [row.request_id, donor.donor_id, response]
  );
  if (response === 'accepted') {
    const [[{ n }]] = await db.query(
      "SELECT COUNT(*) n FROM request_matches WHERE request_id=? AND response='accepted'",
      [row.request_id]
    );
    await db.query('UPDATE blood_requests SET units_secured=? WHERE request_id=?', [n, row.request_id]);
    if (['OPEN', 'MATCHING'].includes(row.status)) await setStatus(row.request_id, 'DONOR_ACCEPTED', req.user.id);
    await notify(row.requester_id, {
      type: 'donor_accepted',
      priority: 'urgent',
      title: `${donor.name} accepted your request`,
      titleBn: `${donor.name} আপনার অনুরোধে রাজি হয়েছেন`,
      body: `${n}/${row.units} unit(s) secured`,
      bodyBn: `${bnDigits(row.units)}টির মধ্যে ${bnDigits(n)}টি ব্যাগ নিশ্চিত`,
      refId: row.request_id,
    });
    // Stop any remaining emergency-chain notifications once enough donors accepted
    if (n >= row.units)
      await db.query("UPDATE request_matches SET response='skipped' WHERE request_id=? AND response='pending'", [
        row.request_id,
      ]);
    req.app.emit('request:accepted', { request_id: row.request_id, secured: n, needed: row.units });
  }
  res.json({ ok: true, response });
}
router.post('/:id/accept', requireAuth, (req, res) => respond(req, res, 'accepted'));
router.post('/:id/decline', requireAuth, (req, res) => respond(req, res, 'declined'));

// Donor moves their own progress: preparing/on-way/arrived (shown to requester)
router.post('/:id/donor-progress', requireAuth, async (req, res) => {
  const allowed = ['preparing', 'on_the_way', 'arrived'];
  if (!allowed.includes(req.body.progress)) return res.status(400).json({ error: 'Invalid progress' });
  const [[row]] = await db.query('SELECT requester_id,hospital,blood_group FROM blood_requests WHERE request_id=?', [
    req.params.id,
  ]);
  if (!row) return res.status(404).json({ error: 'Request not found' });
  emitToUser(row.requester_id, 'donor:progress', {
    request_id: Number(req.params.id),
    donor_user_id: req.user.id,
    progress: req.body.progress,
  });
  const [[me]] = await db.query('SELECT name FROM users WHERE user_id=?', [req.user.id]);
  const text = {
    preparing: ['is getting ready', 'প্রস্তুত হচ্ছেন'],
    on_the_way: ['is on the way', 'রওনা দিয়েছেন'],
    arrived: ['has arrived', 'পৌঁছে গেছেন'],
  }[req.body.progress];
  await notify(row.requester_id, {
    type: 'request_update',
    title: `${me.name} ${text[0]}`,
    titleBn: `${me.name} ${text[1]}`,
    body: `${row.blood_group} at ${row.hospital}`,
    bodyBn: `${row.hospital}-এ ${row.blood_group} রক্ত`,
    refId: Number(req.params.id),
  });
  if (req.body.progress === 'on_the_way')
    await db.query("UPDATE blood_requests SET status='DONOR_ON_WAY' WHERE request_id=? AND status='DONOR_ACCEPTED'", [
      req.params.id,
    ]);
  res.json({ ok: true });
});

// Admin verification
router.post('/:id/verify', requireAuth, requireAdmin, async (req, res) => {
  const v = req.body.verified === false ? 'unverified' : 'verified';
  await db.query('UPDATE blood_requests SET verification=? WHERE request_id=?', [v, req.params.id]);
  res.json({ ok: true, verification: v });
});

function onSocket(_io, socket) {
  socket.on('request:join', (id) => socket.join(`request:${id}`));
  socket.on('request:leave', (id) => socket.leave(`request:${id}`));
}

module.exports = { flag: 'requests', path: 'requests', router, findDuplicates, onSocket };
