const express = require('express');
const db = require('../../core/db');
const { requireAuth, paging } = require('../../core/auth');
const { distanceSql } = require('../../core/helpers');

const router = express.Router();
const MAX_MAP_RESULTS = 250;

function searchParts(q) {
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

  const hasLat = q.lat !== undefined && q.lat !== '';
  const hasLng = q.lng !== undefined && q.lng !== '';
  if (hasLat !== hasLng) {
    return { error: 'Both latitude and longitude are required' };
  }
  const hasGeo = hasLat && hasLng;
  const lat = Number(q.lat);
  const lng = Number(q.lng);
  if (hasGeo && (!Number.isFinite(lat) || lat < -90 || lat > 90 || !Number.isFinite(lng) || lng < -180 || lng > 180)) {
    return { error: 'Invalid coordinates' };
  }
  const maxKm = q.maxKm === undefined || q.maxKm === '' ? null : Number(q.maxKm);
  if (maxKm !== null && (!Number.isFinite(maxKm) || maxKm <= 0 || maxKm > 500)) {
    return { error: 'Invalid maximum distance' };
  }

  const dist = hasGeo ? distanceSql('d', 2) : 'NULL';
  const geoParams = hasGeo ? [lat, lng, lat] : [];
  const having = [];
  const havingParams = [];
  if (hasGeo && maxKm !== null) {
    having.push('distance_km<=?');
    havingParams.push(maxKm);
  }
  let minRating = null;
  if (q.minRating !== undefined && q.minRating !== '') {
    minRating = Number(q.minRating);
    if (!Number.isFinite(minRating) || minRating < 0 || minRating > 5) {
      return { error: 'Invalid minimum rating' };
    }
    having.push('rating>=?');
    havingParams.push(minRating);
  }

  return {
    hasGeo,
    minRating,
    dist,
    where: where.join(' AND '),
    whereParams: params,
    geoParams,
    having: having.length ? ` HAVING ${having.join(' AND ')}` : '',
    havingParams,
    allParams: [...geoParams, ...params, ...havingParams],
  };
}

function donorSelect(parts, map = false) {
  return `SELECT d.donor_id,d.user_id,d.blood_group,d.district,d.area,d.is_available,d.last_donation_date,
           u.name,u.username,u.profile_image,u.phone_verified,
           ${parts.dist} AS distance_km,
           (SELECT ROUND(AVG(stars),1) FROM ratings WHERE target_type='donor' AND target_id=u.user_id) AS rating
           ${map ? ', ROUND(d.latitude,2) AS approx_latitude, ROUND(d.longitude,2) AS approx_longitude' : ''}
      FROM donor_profiles d JOIN users u ON u.user_id=d.user_id
     WHERE ${parts.where}${map ? ' AND d.latitude IS NOT NULL AND d.longitude IS NOT NULL' : ''}`;
}

// GET /api/search/donors?bloodGroup=O+&district=Chattogram&lat=&lng=&maxKm=10
router.get('/donors', requireAuth, async (req, res) => {
  const { page, limit, offset } = paging(req);
  const parts = searchParts(req.query);
  if (parts.error) return res.status(400).json({ error: parts.error });
  const inner = `SELECT * FROM (${donorSelect(parts)}) t${parts.having}`;
  const [[{ total }]] = await db.query(`SELECT COUNT(*) total FROM (${inner}) c`, parts.allParams);
  const order = parts.hasGeo ? 'ORDER BY distance_km IS NULL, distance_km ASC' : 'ORDER BY is_available DESC, name ASC';
  const [rows] = await db.query(`${inner} ${order} LIMIT ? OFFSET ?`, [...parts.allParams, limit, offset]);
  res.json({
    page,
    limit,
    total,
    pages: Math.ceil(total / limit),
    data: rows.map((r) => ({ ...r, distance_km: r.distance_km == null ? null : Math.round(Number(r.distance_km)) })),
  });
});

// Map pins use coordinates rounded to roughly kilometre precision; exact donor locations stay private.
router.get('/donors/map', requireAuth, async (req, res) => {
  const parts = searchParts(req.query);
  if (parts.error) return res.status(400).json({ error: parts.error });
  if (!parts.hasGeo) return res.status(400).json({ error: 'Location is required for map search' });
  const maxKm = req.query.maxKm === undefined || req.query.maxKm === '' ? 50 : Number(req.query.maxKm);
  if (!Number.isFinite(maxKm) || maxKm <= 0 || maxKm > 500) {
    return res.status(400).json({ error: 'Invalid maximum distance' });
  }
  const having = ['distance_km<=?'];
  const havingParams = [maxKm];
  if (parts.minRating !== null) {
    having.push('rating>=?');
    havingParams.push(parts.minRating);
  }
  const sql = `${donorSelect(parts, true)}
    HAVING ${having.join(' AND ')}
    ORDER BY distance_km ASC
    LIMIT ?`;
  const [rows] = await db.query(sql, [...parts.geoParams, ...parts.whereParams, ...havingParams, MAX_MAP_RESULTS]);
  res.json({
    data: rows.map((r) => ({
      ...r,
      distance_km: r.distance_km == null ? null : Math.round(Number(r.distance_km)),
      approx_latitude: r.approx_latitude == null ? null : Number(r.approx_latitude),
      approx_longitude: r.approx_longitude == null ? null : Number(r.approx_longitude),
    })),
  });
});

module.exports = { flag: 'search', path: 'search', router, searchParts };
