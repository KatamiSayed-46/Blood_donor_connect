const express = require('express');
const db = require('../../core/db');
const { requireAuth } = require('../../core/auth');
const { emitToRoom } = require('../../core/realtime');

const router = express.Router();

async function squadView(squadId) {
  const [[s]] = await db.query(
    `SELECT s.*, r.blood_group, r.units, r.units_secured, r.hospital, r.required_at FROM squads s JOIN blood_requests r ON r.request_id=s.request_id WHERE s.squad_id=?`,
    [squadId]
  );
  if (!s) return null;
  const [members] = await db.query(
    `SELECT m.user_id,m.role,u.name,u.username FROM squad_members m JOIN users u ON u.user_id=m.user_id WHERE m.squad_id=?`,
    [squadId]
  );
  const donors = members.filter((m) => m.role === 'donor').length;
  return { ...s, members, donors_joined: donors, units_remaining: Math.max(0, s.units - s.units_secured) };
}

// Requester creates a temporary squad for a request
router.post('/', requireAuth, async (req, res) => {
  const [[r]] = await db.query('SELECT * FROM blood_requests WHERE request_id=? AND requester_id=?', [
    req.body.request_id,
    req.user.id,
  ]);
  if (!r) return res.status(404).json({ error: 'Request not found' });
  const [[u]] = await db.query('SELECT name FROM users WHERE user_id=?', [req.user.id]);
  const name = req.body.name || `${u.name.split(' ')[0]}'s Emergency Squad`;
  const [ex] = await db.query('SELECT squad_id FROM squads WHERE request_id=?', [r.request_id]);
  if (ex.length) return res.json(await squadView(ex[0].squad_id));
  const [ins] = await db.query('INSERT INTO squads (request_id,name,created_by) VALUES (?,?,?)', [
    r.request_id,
    name,
    req.user.id,
  ]);
  await db.query('INSERT INTO squad_members (squad_id,user_id,role) VALUES (?,?,?)', [
    ins.insertId,
    req.user.id,
    'volunteer',
  ]);
  res.status(201).json(await squadView(ins.insertId));
});

router.get('/by-request/:requestId', requireAuth, async (req, res) => {
  const [[s]] = await db.query('SELECT squad_id FROM squads WHERE request_id=?', [req.params.requestId]);
  res.json(s ? await squadView(s.squad_id) : null);
});

router.get('/:id', requireAuth, async (req, res) => {
  const v = await squadView(req.params.id);
  if (!v) return res.status(404).json({ error: 'Squad not found' });
  res.json(v);
});

// Anyone with the link can join as donor (if they have a donor profile) or volunteer (friend/relative)
router.post('/:id/join', requireAuth, async (req, res) => {
  const [[d]] = await db.query('SELECT 1 x FROM donor_profiles WHERE user_id=?', [req.user.id]);
  const role = req.body.role === 'donor' && d ? 'donor' : 'volunteer';
  await db.query(
    'INSERT INTO squad_members (squad_id,user_id,role) VALUES (?,?,?) ON DUPLICATE KEY UPDATE role=VALUES(role)',
    [req.params.id, req.user.id, role]
  );
  const v = await squadView(req.params.id);
  emitToRoom(`request:${v.request_id}`, 'squad:update', v);
  res.json(v);
});

router.post('/:id/leave', requireAuth, async (req, res) => {
  await db.query('DELETE FROM squad_members WHERE squad_id=? AND user_id=?', [req.params.id, req.user.id]);
  const v = await squadView(req.params.id);
  if (v) emitToRoom(`request:${v.request_id}`, 'squad:update', v);
  res.json({ ok: true });
});

module.exports = { flag: 'squads', path: 'squads', router };
