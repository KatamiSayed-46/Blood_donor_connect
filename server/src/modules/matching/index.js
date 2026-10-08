const express = require('express');
const db = require('../../core/db');
const { requireAuth } = require('../../core/auth');
const { rankDonors } = require('../../core/matching');

const router = express.Router();

// Ranked volunteer donors for a request (visible to the requester or an admin)
router.get('/request/:id', requireAuth, async (req, res) => {
  const [[request]] = await db.query('SELECT * FROM blood_requests WHERE request_id=?', [req.params.id]);
  if (!request || (request.requester_id !== req.user.id && req.user.role !== 'admin'))
    return res.status(404).json({ error: 'Request not found' });
  const donors = await rankDonors(request, { limit: Number(req.query.limit) || 20 });
  res.json({
    request_id: request.request_id,
    note: 'Ranking uses logistics (travel time, distance, availability, response history). It is not a medical compatibility assessment.',
    donors,
  });
});

module.exports = { flag: 'matching', path: 'matching', router };
