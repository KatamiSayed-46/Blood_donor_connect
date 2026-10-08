const express = require('express');
const db = require('../../core/db');
const { requireAuth, paging } = require('../../core/auth');
const { distanceSql } = require('../../core/helpers');

const router = express.Router();

// GET /api/search/donors?bloodGroup=O+&district=Chittagong&area=&available=1&lat=&lng=&maxKm=10&minRating=4&page=1&limit=10
router.get('/donors', requireAuth, async (req, res) => {
  const { page, limit, offset } = paging(req);
  const q = req.query;
  const where = ['u.is_suspended=0'];
  const params = [];
  if (q.bloodGroup) {
    where.push('d.blood_group=?');
    params.push(q.bloodGroup);
  }
  if (q.district) {
    where.push('d.district=?');
    params.push(q.district);
  }
  if (q.area) {
    where.push('d.area LIKE ?');
    params.push(`%${q.area}%`);
  }
  if (q.available === '1') where.push('d.is_available=1');
  if (q.notDonatedSince) {
    where.push('(d.last_donation_date IS NULL OR d.last_donation_date<=?)');
    params.push(q.notDonatedSince);
  }

  const hasGeo = q.lat && q.lng;
  const dist = hasGeo ? distanceSql('d') : 'NULL';
  const geoParams = hasGeo ? [Number(q.lat), Number(q.lng), Number(q.lat)] : [];
  let having = '';
  const havingParams = [];
  if (hasGeo && q.maxKm) {
    having += ' AND distance_km<=?';
    havingParams.push(Number(q.maxKm));
  }
  if (q.minRating) {
    having += ' AND (rating>=?)';
    havingParams.push(Number(q.minRating));
  }

  const base = `
    SELECT d.donor_id,d.user_id,d.blood_group,d.district,d.area,d.is_available,d.last_donation_date,
           u.name,u.username,u.profile_image,u.phone_verified,
           ${dist} AS distance_km,
           (SELECT ROUND(AVG(stars),1) FROM ratings WHERE target_type='donor' AND target_id=u.user_id) AS rating
      FROM donor_profiles d JOIN users u ON u.user_id=d.user_id
     WHERE ${where.join(' AND ')}`;
  const inner = `SELECT * FROM (${base}) t WHERE 1=1${having}`;
  const allParams = [...geoParams, ...params, ...havingParams];

  const [[{ total }]] = await db.query(`SELECT COUNT(*) total FROM (${inner}) c`, allParams);
  const order = hasGeo ? 'ORDER BY distance_km IS NULL, distance_km ASC' : 'ORDER BY is_available DESC, name ASC';
  const [rows] = await db.query(`${inner} ${order} LIMIT ? OFFSET ?`, [...allParams, limit, offset]);
  res.json({
    page,
    limit,
    total,
    pages: Math.ceil(total / limit),
    data: rows.map((r) => ({ ...r, distance_km: r.distance_km == null ? null : Math.round(r.distance_km * 10) / 10 })),
  });
});

module.exports = { flag: 'search', path: 'search', router };
