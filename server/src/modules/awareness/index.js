const express = require('express');
const db = require('../../core/db');
const { paging } = require('../../core/auth');

const router = express.Router();

// Public: awareness videos, articles and FAQ (videos are embedded from YouTube by id)
router.get('/', async (req, res) => {
  const { page, limit, offset } = paging(req, 50);
  const where = req.query.kind ? 'WHERE kind=?' : '';
  const params = req.query.kind ? [req.query.kind] : [];
  const [[{ total }]] = await db.query(`SELECT COUNT(*) total FROM awareness_content ${where}`, params);
  const [rows] = await db.query(`SELECT * FROM awareness_content ${where} ORDER BY content_id LIMIT ? OFFSET ?`, [
    ...params,
    limit,
    offset,
  ]);
  res.json({ page, limit, total, pages: Math.ceil(total / limit), data: rows });
});

module.exports = { flag: 'awareness', path: 'awareness', router };
