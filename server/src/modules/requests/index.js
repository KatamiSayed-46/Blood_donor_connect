const express = require('express');
const db = require('../../core/db');
const { requireAuth, requireAdmin, paging } = require('../../core/auth');
const { GROUPS, parseUtc } = require('../../core/helpers');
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
  res.status(201).json({ ...row, duplicates: dups });
});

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
router.get('/for-me', requireAuth, async (req, res) => {
  const [rows] = await db.query(
    `${SELECT} JOIN request_matches m ON m.request_id=r.request_id
       JOIN donor_profiles d ON d.donor_id=m.donor_id
      WHERE d.user_id=? AND m.response IN ('pending','accepted') ORDER BY r.required_at ASC LIMIT 50`,
    [req.user.id]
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
  const [m] = await db.query(
    `SELECT d.user_id FROM request_matches m JOIN donor_profiles d ON d.donor_id=m.donor_id WHERE m.request_id=? AND m.response='accepted'`,
    [row.request_id]
  );
  for (const x of m)
    await notify(x.user_id, {
      type: 'request_update',
      title: `Request update: ${status.replace(/_/g, ' ')}`,
      body: `${row.blood_group} at ${row.hospital}`,
      refId: row.request_id,
    });
  res.json({ ok: true, status });
});

router.delete('/:id', requireAuth, async (req, res) => {
  const [[row]] = await db.query('SELECT * FROM blood_requests WHERE request_id=?', [req.params.id]);
  if (!row || (row.requester_id !== req.user.id && req.user.role !== 'admin'))
    return res.status(404).json({ error: 'Request not found' });
  await setStatus(row.request_id, 'CANCELLED', req.user.id);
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
      body: `${n}/${row.units} unit(s) secured`,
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
