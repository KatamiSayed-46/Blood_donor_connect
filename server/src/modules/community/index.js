const express = require('express');
const db = require('../../core/db');
const { requireAuth, paging } = require('../../core/auth');
const { emitToRoom } = require('../../core/realtime');

const router = express.Router();

const counts = async (postId) => {
  const [[r]] = await db.query(
    `SELECT SUM(reaction='like') likes, SUM(reaction='dislike') dislikes,
            (SELECT COUNT(*) FROM comments WHERE post_id=?) comments FROM post_reactions WHERE post_id=?`,
    [postId, postId]
  );
  return {
    post_id: Number(postId),
    likes: Number(r.likes) || 0,
    dislikes: Number(r.dislikes) || 0,
    comments: Number(r.comments) || 0,
  };
};

router.get('/posts', requireAuth, async (req, res) => {
  const { page, limit, offset } = paging(req);
  const [[{ total }]] = await db.query('SELECT COUNT(*) total FROM posts WHERE is_removed=0');
  const [rows] = await db.query(
    `SELECT p.post_id,p.body,p.image_url,p.created_at,u.user_id,u.name,u.username,u.profile_image,
            (SELECT COUNT(*) FROM post_reactions WHERE post_id=p.post_id AND reaction='like') likes,
            (SELECT COUNT(*) FROM post_reactions WHERE post_id=p.post_id AND reaction='dislike') dislikes,
            (SELECT COUNT(*) FROM comments WHERE post_id=p.post_id) comments,
            (SELECT reaction FROM post_reactions WHERE post_id=p.post_id AND user_id=?) my_reaction,
            (SELECT ROUND(AVG(stars),1) FROM ratings WHERE target_type='post' AND target_id=p.post_id) rating
       FROM posts p JOIN users u ON u.user_id=p.user_id WHERE p.is_removed=0
      ORDER BY p.post_id DESC LIMIT ? OFFSET ?`,
    [req.user.id, limit, offset]
  );
  res.json({ page, limit, total, pages: Math.ceil(total / limit), data: rows });
});

router.post('/posts', requireAuth, async (req, res) => {
  const { body, image_url } = req.body;
  if (!body?.trim()) return res.status(400).json({ error: 'Post text required' });
  const [r] = await db.query('INSERT INTO posts (user_id,body,image_url) VALUES (?,?,?)', [
    req.user.id,
    body.trim(),
    image_url || null,
  ]);
  const [[post]] = await db.query(
    'SELECT p.post_id,p.body,p.image_url,p.created_at,u.user_id,u.name,u.username,u.profile_image,0 likes,0 dislikes,0 comments,NULL my_reaction FROM posts p JOIN users u ON u.user_id=p.user_id WHERE p.post_id=?',
    [r.insertId]
  );
  emitToRoom('feed', 'post:new', post);
  res.status(201).json(post);
});

router.delete('/posts/:id', requireAuth, async (req, res) => {
  const [r] = await db.query('UPDATE posts SET is_removed=1 WHERE post_id=? AND (user_id=? OR ?)', [
    req.params.id,
    req.user.id,
    req.user.role === 'admin',
  ]);
  if (!r.affectedRows) return res.status(404).json({ error: 'Post not found' });
  emitToRoom('feed', 'post:removed', { post_id: Number(req.params.id) });
  res.json({ ok: true });
});

// Like / dislike toggle: sending the same reaction again removes it
router.post('/posts/:id/react', requireAuth, async (req, res) => {
  const reaction = req.body.reaction;
  const [[exists]] = await db.query('SELECT 1 x FROM posts WHERE post_id=? AND is_removed=0', [req.params.id]);
  if (!exists) return res.status(404).json({ error: 'Post not found' });
  if (!['like', 'dislike'].includes(reaction)) return res.status(400).json({ error: 'Invalid reaction' });
  const [[cur]] = await db.query('SELECT reaction FROM post_reactions WHERE post_id=? AND user_id=?', [
    req.params.id,
    req.user.id,
  ]);
  if (cur?.reaction === reaction)
    await db.query('DELETE FROM post_reactions WHERE post_id=? AND user_id=?', [req.params.id, req.user.id]);
  else
    await db.query('REPLACE INTO post_reactions (post_id,user_id,reaction) VALUES (?,?,?)', [
      req.params.id,
      req.user.id,
      reaction,
    ]);
  const c = await counts(req.params.id);
  emitToRoom('feed', 'post:counts', c);
  res.json({ ...c, my_reaction: cur?.reaction === reaction ? null : reaction });
});

router.get('/posts/:id/comments', requireAuth, async (req, res) => {
  const { page, limit, offset } = paging(req);
  const [[{ total }]] = await db.query('SELECT COUNT(*) total FROM comments WHERE post_id=?', [req.params.id]);
  const [rows] = await db.query(
    `SELECT c.comment_id,c.post_id,c.body,c.created_at,c.edited_at,u.user_id,u.name,u.username,u.profile_image FROM comments c JOIN users u ON u.user_id=c.user_id
      WHERE c.post_id=? ORDER BY c.comment_id DESC LIMIT ? OFFSET ?`,
    [req.params.id, limit, offset]
  );
  res.json({ page, limit, total, pages: Math.ceil(total / limit), data: rows });
});

router.post('/posts/:id/comments', requireAuth, async (req, res) => {
  if (!req.body.body?.trim()) return res.status(400).json({ error: 'Comment required' });
  const [[exists]] = await db.query('SELECT 1 x FROM posts WHERE post_id=? AND is_removed=0', [req.params.id]);
  if (!exists) return res.status(404).json({ error: 'Post not found' });
  const [r] = await db.query('INSERT INTO comments (post_id,user_id,body) VALUES (?,?,?)', [
    req.params.id,
    req.user.id,
    req.body.body.trim(),
  ]);
  const [[c]] = await db.query(
    'SELECT c.comment_id,c.post_id,c.body,c.created_at,c.edited_at,u.user_id,u.name,u.username,u.profile_image FROM comments c JOIN users u ON u.user_id=c.user_id WHERE c.comment_id=?',
    [r.insertId]
  );
  emitToRoom(`post:${req.params.id}`, 'comment:new', c); // live, no refresh
  emitToRoom('feed', 'post:counts', await counts(req.params.id));
  res.status(201).json(c);
});

const COMMENT = `SELECT c.comment_id,c.post_id,c.body,c.created_at,c.edited_at,u.user_id,u.name,u.username,u.profile_image
                   FROM comments c JOIN users u ON u.user_id=c.user_id WHERE c.comment_id=?`;

// Only the author can edit a comment
router.put('/comments/:id', requireAuth, async (req, res) => {
  const body = String(req.body.body || '').trim();
  if (!body) return res.status(400).json({ error: 'Comment required' });
  const [[c]] = await db.query('SELECT user_id, post_id FROM comments WHERE comment_id=?', [req.params.id]);
  if (!c) return res.status(404).json({ error: 'Comment not found' });
  if (c.user_id !== req.user.id) return res.status(403).json({ error: 'You can only edit your own comments' });
  await db.query('UPDATE comments SET body=?, edited_at=NOW() WHERE comment_id=?', [
    body.slice(0, 1000),
    req.params.id,
  ]);
  const [[updated]] = await db.query(COMMENT, [req.params.id]);
  emitToRoom(`post:${c.post_id}`, 'comment:updated', updated);
  res.json(updated);
});

// The author or an admin (moderator) can delete a comment
router.delete('/comments/:id', requireAuth, async (req, res) => {
  const [[c]] = await db.query('SELECT user_id, post_id FROM comments WHERE comment_id=?', [req.params.id]);
  if (!c) return res.status(404).json({ error: 'Comment not found' });
  if (c.user_id !== req.user.id && req.user.role !== 'admin')
    return res.status(403).json({ error: 'You can only delete your own comments' });
  await db.query('DELETE FROM comments WHERE comment_id=?', [req.params.id]);
  emitToRoom(`post:${c.post_id}`, 'comment:deleted', { comment_id: Number(req.params.id), post_id: c.post_id });
  emitToRoom('feed', 'post:counts', await counts(c.post_id));
  res.json({ ok: true });
});

router.post('/report', requireAuth, async (req, res) => {
  const { target_type, target_id, reason } = req.body;
  if (!['request', 'user', 'post'].includes(target_type) || !target_id || !reason)
    return res.status(400).json({ error: 'Invalid report' });
  await db.query('INSERT INTO reports (reporter_id,target_type,target_id,reason) VALUES (?,?,?,?)', [
    req.user.id,
    target_type,
    target_id,
    reason,
  ]);
  res.status(201).json({ ok: true });
});

function onSocket(_io, socket) {
  socket.on('feed:join', () => socket.join('feed'));
  socket.on('feed:leave', () => socket.leave('feed'));
  socket.on('post:join', (id) => socket.join(`post:${id}`));
  socket.on('post:leave', (id) => socket.leave(`post:${id}`));
}

module.exports = { flag: 'community', path: 'community', router, onSocket };
