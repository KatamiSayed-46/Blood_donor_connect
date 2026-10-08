const express = require('express');
const db = require('../../core/db');
const { requireAuth, paging } = require('../../core/auth');

const router = express.Router();

router.get('/', requireAuth, async (req, res) => {
  const { page, limit, offset } = paging(req);
  const [[{ total }]] = await db.query('SELECT COUNT(*) total FROM notifications WHERE user_id=?', [req.user.id]);
  const [rows] = await db.query(
    'SELECT * FROM notifications WHERE user_id=? ORDER BY notification_id DESC LIMIT ? OFFSET ?',
    [req.user.id, limit, offset]
  );
  res.json({ page, limit, total, pages: Math.ceil(total / limit), data: rows });
});

router.get('/unread-count', requireAuth, async (req, res) => {
  const [[r]] = await db.query('SELECT COUNT(*) n FROM notifications WHERE user_id=? AND is_read=0', [req.user.id]);
  res.json({ count: r.n });
});

router.post('/read-all', requireAuth, async (req, res) => {
  await db.query('UPDATE notifications SET is_read=1 WHERE user_id=?', [req.user.id]);
  res.json({ ok: true });
});

router.post('/:id/read', requireAuth, async (req, res) => {
  await db.query('UPDATE notifications SET is_read=1 WHERE notification_id=? AND user_id=?', [
    req.params.id,
    req.user.id,
  ]);
  res.json({ ok: true });
});

// FCM device token registration (push is sent when FCM credentials are configured)
router.post('/device-token', requireAuth, async (req, res) => {
  if (!req.body.token) return res.status(400).json({ error: 'token required' });
  await db.query('INSERT IGNORE INTO device_tokens (user_id,token) VALUES (?,?)', [req.user.id, req.body.token]);
  res.json({ ok: true });
});

module.exports = { flag: 'notifications', path: 'notifications', router };
