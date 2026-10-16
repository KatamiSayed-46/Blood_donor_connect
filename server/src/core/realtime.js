const db = require('./db');

let io = null;
const online = new Map(); // userId -> socket count

function setIo(instance) {
  io = instance;
}

function emitToUser(userId, event, payload) {
  if (io) io.to(`user:${userId}`).emit(event, payload);
}

function emitToRoom(room, event, payload) {
  if (io) io.to(room).emit(event, payload);
}

function userConnected(socket) {
  const id = socket.user.id;
  socket.join(`user:${id}`);
  online.set(id, (online.get(id) || 0) + 1);
  if (io) io.emit('presence', { userId: id, online: true });
}

function userDisconnected(socket) {
  const id = socket.user.id;
  const n = (online.get(id) || 1) - 1;
  if (n <= 0) {
    online.delete(id);
    if (io) io.emit('presence', { userId: id, online: false });
  } else online.set(id, n);
}

const isOnline = (id) => online.has(Number(id));

// Store an in-app notification and push it live. Email/SMS are mocked (logged).
// titleBn/bodyBn: Bangla text shown when the app is in Bangla.
async function notify(
  userId,
  { type, title, body = null, titleBn = null, bodyBn = null, priority = 'normal', refId = null, channel = 'app' }
) {
  const [r] = await db.query(
    'INSERT INTO notifications (user_id,type,priority,title,title_bn,body,body_bn,ref_id,channel) VALUES (?,?,?,?,?,?,?,?,?)',
    [userId, type, priority, title, titleBn, body, bodyBn, refId, channel]
  );
  const n = {
    notification_id: r.insertId,
    type,
    priority,
    title,
    title_bn: titleBn,
    body,
    body_bn: bodyBn,
    ref_id: refId,
    channel,
    is_read: 0,
  };
  emitToUser(userId, 'notification', n);
  if (channel !== 'app') console.log(`[mock ${channel}] to user ${userId}: ${title} - ${body}`);
  return n;
}

module.exports = { setIo, emitToUser, emitToRoom, userConnected, userDisconnected, isOnline, notify };
