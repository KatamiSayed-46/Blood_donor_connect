const express = require('express');
const db = require('../../core/db');
const { requireAuth } = require('../../core/auth');
const { emitToRoom } = require('../../core/realtime');

const router = express.Router();

async function summary(type, id) {
  const [[r]] = await db.query(
    'SELECT ROUND(AVG(stars),2) average, COUNT(*) count FROM ratings WHERE target_type=? AND target_id=?',
    [type, id]
  );
  return {
    target_type: type,
    target_id: Number(id),
    average: r.average == null ? 0 : Number(r.average),
    count: r.count,
  };
}

// Rate a donor (target_id = user_id), a post, or the app (target_id = 0). One rating per user per target; re-rating updates it.
router.post('/', requireAuth, async (req, res) => {
  const { target_type, stars, feedback } = req.body;
  const target_id = target_type === 'app' ? 0 : Number(req.body.target_id);
  if (!['donor', 'post', 'app'].includes(target_type)) return res.status(400).json({ error: 'Invalid target' });
  if (!(stars >= 1 && stars <= 5)) return res.status(400).json({ error: 'Stars must be 1-5' });
  if (target_type === 'donor' && target_id === req.user.id)
    return res.status(400).json({ error: 'You cannot rate yourself' });
  await db.query(
    `INSERT INTO ratings (rater_id,target_type,target_id,stars,feedback) VALUES (?,?,?,?,?)
     ON DUPLICATE KEY UPDATE stars=VALUES(stars), feedback=VALUES(feedback)`,
    [req.user.id, target_type, target_id, stars, feedback || null]
  );
  const s = await summary(target_type, target_id);
  emitToRoom('feed', 'rating:update', s); // live average
  res.json(s);
});

router.get('/:type/:id', requireAuth, async (req, res) => {
  const s = await summary(req.params.type, req.params.type === 'app' ? 0 : req.params.id);
  const [[mine]] = await db.query('SELECT stars FROM ratings WHERE rater_id=? AND target_type=? AND target_id=?', [
    req.user.id,
    s.target_type,
    s.target_id,
  ]);
  res.json({ ...s, my_stars: mine?.stars || null });
});

module.exports = { flag: 'ratings', path: 'ratings', router };
