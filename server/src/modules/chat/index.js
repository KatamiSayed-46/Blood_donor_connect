const express = require('express');
const db = require('../../core/db');
const { requireAuth, paging } = require('../../core/auth');
const { emitToUser, isOnline, notify } = require('../../core/realtime');

const router = express.Router();

async function saveAndSend(from, { to, body, request_id }) {
  const [r] = await db.query('INSERT INTO messages (request_id,sender_id,receiver_id,body,status) VALUES (?,?,?,?,?)', [
    request_id || null,
    from,
    to,
    body,
    isOnline(to) ? 'delivered' : 'sent',
  ]);
  const [[msg]] = await db.query('SELECT * FROM messages WHERE message_id=?', [r.insertId]);
  emitToUser(to, 'chat:message', msg);
  emitToUser(from, 'chat:message', msg);
  if (!isOnline(to)) {
    const [[u]] = await db.query('SELECT name FROM users WHERE user_id=?', [from]);
    await notify(to, {
      type: 'message',
      title: `New message from ${u.name}`,
      titleBn: `${u.name} আপনাকে মেসেজ পাঠিয়েছেন`,
      body: body.slice(0, 80),
      bodyBn: body.slice(0, 80),
      refId: from,
    });
  }
  return msg;
}

router.get('/conversations', requireAuth, async (req, res) => {
  const me = req.user.id;
  const [rows] = await db.query(
    `SELECT u.user_id,u.name,u.username,u.profile_image,m.body last_message,m.created_at last_at,
            (SELECT COUNT(*) FROM messages x WHERE x.sender_id=u.user_id AND x.receiver_id=? AND x.status<>'read') unread
       FROM messages m
       JOIN users u ON u.user_id = IF(m.sender_id=?, m.receiver_id, m.sender_id)
      WHERE m.message_id IN (SELECT MAX(message_id) FROM messages WHERE sender_id=? OR receiver_id=? GROUP BY LEAST(sender_id,receiver_id), GREATEST(sender_id,receiver_id))
      ORDER BY m.message_id DESC`,
    [me, me, me, me]
  );
  res.json(rows.map((r) => ({ ...r, online: isOnline(r.user_id) })));
});

router.get('/with/:userId', requireAuth, async (req, res) => {
  const { page, limit, offset } = paging(req, 100);
  const me = req.user.id;
  const other = Number(req.params.userId);
  const [rows] = await db.query(
    `SELECT * FROM messages WHERE (sender_id=? AND receiver_id=?) OR (sender_id=? AND receiver_id=?) ORDER BY message_id DESC LIMIT ? OFFSET ?`,
    [me, other, other, me, limit, offset]
  );
  await db.query("UPDATE messages SET status='read' WHERE sender_id=? AND receiver_id=? AND status<>'read'", [
    other,
    me,
  ]);
  emitToUser(other, 'chat:read', { by: me });
  const [[u]] = await db.query('SELECT user_id,name,username,profile_image FROM users WHERE user_id=?', [other]);
  res.json({ user: u && { ...u, online: isOnline(other) }, page, data: rows.reverse() });
});

router.post('/send', requireAuth, async (req, res) => {
  const { to, body, request_id } = req.body;
  if (!to || !body?.trim()) return res.status(400).json({ error: 'Recipient and message required' });
  res.status(201).json(await saveAndSend(req.user.id, { to: Number(to), body: body.trim(), request_id }));
});

function onSocket(_io, socket) {
  const me = socket.user.id;
  socket.on('chat:send', async (p, ack) => {
    if (!p?.to || !p?.body?.trim()) return ack && ack({ error: 'invalid' });
    const msg = await saveAndSend(me, { to: Number(p.to), body: p.body.trim(), request_id: p.request_id });
    ack && ack({ ok: true, message: msg });
  });
  socket.on('chat:typing', (p) => p?.to && emitToUser(p.to, 'chat:typing', { from: me, typing: !!p.typing }));
  socket.on('chat:read', async (p) => {
    if (!p?.from) return;
    await db.query("UPDATE messages SET status='read' WHERE sender_id=? AND receiver_id=? AND status<>'read'", [
      p.from,
      me,
    ]);
    emitToUser(p.from, 'chat:read', { by: me });
  });
}

module.exports = { flag: 'chat', path: 'chat', router, onSocket };
