const express = require('express');
const db = require('../../core/db');
const { requireAuth, requireAdmin, paging } = require('../../core/auth');

const router = express.Router();
router.use(requireAuth, requireAdmin);

router.get('/stats', async (_req, res) => {
  const one = async (sql) => (await db.query(sql))[0][0].n;
  res.json({
    total_users: await one('SELECT COUNT(*) n FROM users'),
    active_donors: await one('SELECT COUNT(*) n FROM donor_profiles WHERE is_available=1'),
    open_requests: await one(
      "SELECT COUNT(*) n FROM blood_requests WHERE status IN ('OPEN','MATCHING','DONOR_ACCEPTED','DONOR_ON_WAY')"
    ),
    completed_donations: await one('SELECT COUNT(*) n FROM donation_history'),
    verified_requests: await one("SELECT COUNT(*) n FROM blood_requests WHERE verification='verified'"),
    emergency_requests: await one("SELECT COUNT(*) n FROM blood_requests WHERE urgency IN ('urgent','critical')"),
    open_reports: await one("SELECT COUNT(*) n FROM reports WHERE status='open'"),
  });
});

router.get('/users', async (req, res) => {
  const { page, limit, offset } = paging(req);
  const q = `%${req.query.q || ''}%`;
  const [[{ total }]] = await db.query(
    'SELECT COUNT(*) total FROM users WHERE name LIKE ? OR username LIKE ? OR email LIKE ?',
    [q, q, q]
  );
  const [rows] = await db.query(
    'SELECT user_id,name,username,email,phone,role,email_verified,phone_verified,is_suspended,created_at FROM users WHERE name LIKE ? OR username LIKE ? OR email LIKE ? ORDER BY user_id DESC LIMIT ? OFFSET ?',
    [q, q, q, limit, offset]
  );
  res.json({ page, limit, total, pages: Math.ceil(total / limit), data: rows });
});

router.post('/users/:id/suspend', async (req, res) => {
  await db.query('UPDATE users SET is_suspended=? WHERE user_id=? AND role<>"admin"', [
    req.body.suspended === false ? 0 : 1,
    req.params.id,
  ]);
  res.json({ ok: true });
});

router.get('/requests', async (req, res) => {
  const { page, limit, offset } = paging(req);
  const [[{ total }]] = await db.query('SELECT COUNT(*) total FROM blood_requests');
  const [rows] = await db.query(
    'SELECT r.*, u.name requester_name FROM blood_requests r JOIN users u ON u.user_id=r.requester_id ORDER BY r.request_id DESC LIMIT ? OFFSET ?',
    [limit, offset]
  );
  res.json({ page, limit, total, pages: Math.ceil(total / limit), data: rows });
});

router.get('/reports', async (_req, res) => {
  const [rows] = await db.query(
    'SELECT rp.*, u.username reporter FROM reports rp JOIN users u ON u.user_id=rp.reporter_id ORDER BY rp.status="open" DESC, rp.report_id DESC LIMIT 100'
  );
  res.json(rows);
});

router.post('/reports/:id/resolve', async (req, res) => {
  const status = req.body.status === 'dismissed' ? 'dismissed' : 'resolved';
  await db.query('UPDATE reports SET status=? WHERE report_id=?', [status, req.params.id]);
  res.json({ ok: true, status });
});

router.delete('/posts/:id', async (req, res) => {
  await db.query('UPDATE posts SET is_removed=1 WHERE post_id=?', [req.params.id]);
  res.json({ ok: true });
});

module.exports = { flag: 'admin', path: 'admin', router };
