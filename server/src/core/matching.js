const db = require('./db');
const { donorGroupsFor, haversineKm, RARE, parseUtc, localHour } = require('./helpers');

// Notification priority from time left, blood-group rarity and the request's urgency
function priorityFor(request) {
  const hoursLeft = (parseUtc(request.required_at) - Date.now()) / 3600e3;
  if (request.urgency === 'critical' || hoursLeft <= 1) return 'critical';
  if (request.urgency === 'urgent' || hoursLeft <= 6 || RARE.slice(0, 2).includes(request.blood_group)) return 'urgent';
  return 'normal';
}

// Travel time in minutes. Uses Google Distance Matrix when a key is configured, otherwise an estimate
// (average city speed) so the feature works offline in demos.
async function travelMinutes(origins, dest) {
  const out = origins.map((o) => ({ km: haversineKm(o.lat, o.lng, dest.lat, dest.lng) }));
  out.forEach((o) => {
    o.minutes = Math.round(((o.km * 1.35) / 25) * 60 + 3);
    o.source = 'estimated';
  });
  const key = process.env.GOOGLE_MAPS_KEY;
  if (!key || !origins.length) return out;
  try {
    for (let i = 0; i < origins.length; i += 25) {
      const chunk = origins.slice(i, i + 25);
      const url =
        'https://maps.googleapis.com/maps/api/distancematrix/json?' +
        new URLSearchParams({
          origins: chunk.map((o) => `${o.lat},${o.lng}`).join('|'),
          destinations: `${dest.lat},${dest.lng}`,
          departure_time: 'now',
          key,
        });
      const j = await (await fetch(url)).json();
      (j.rows || []).forEach((row, k) => {
        const el = row.elements?.[0];
        if (el?.status === 'OK') {
          out[i + k].minutes = Math.round((el.duration_in_traffic || el.duration).value / 60);
          out[i + k].km = el.distance.value / 1000;
          out[i + k].source = 'google';
        }
      });
    }
  } catch (e) {
    console.warn('Distance Matrix failed, using estimates:', e.message);
  }
  return out;
}

// Rank volunteer donors by logistics. NOT a medical compatibility engine: blood-group rules only filter candidates.
async function rankDonors(request, { exclude = [], limit = 20 } = {}) {
  const groups = donorGroupsFor(request.blood_group);
  const [rows] = await db.query(
    `SELECT d.donor_id,d.user_id,d.blood_group,d.latitude,d.longitude,d.district,d.usual_active_hour,d.last_donation_date,u.name,u.phone
       FROM donor_profiles d JOIN users u ON u.user_id=d.user_id
      WHERE d.blood_group IN (?) AND d.is_available=1 AND u.is_suspended=0 AND d.user_id<>?
        ${exclude.length ? 'AND d.donor_id NOT IN (?)' : ''}`,
    exclude.length ? [groups, request.requester_id, exclude] : [groups, request.requester_id]
  );
  if (!rows.length) return [];

  const hasDest = request.latitude != null && request.longitude != null;
  const withGeo = rows.filter((r) => r.latitude != null && r.longitude != null && hasDest);
  const dest = { lat: Number(request.latitude), lng: Number(request.longitude) };
  const trips = hasDest
    ? await travelMinutes(
        withGeo.map((r) => ({ lat: Number(r.latitude), lng: Number(r.longitude) })),
        dest
      )
    : [];
  const tripById = new Map(withGeo.map((r, i) => [r.donor_id, trips[i]]));

  const urgency = priorityFor(request);
  const etaWeight = urgency === 'critical' ? 0.4 : urgency === 'urgent' ? 0.3 : 0.2;
  const hourNow = localHour();

  const scored = [];
  for (const r of rows) {
    const trip = tripById.get(r.donor_id);
    const [[hist]] = await db.query(
      `SELECT COUNT(*) n, SUM(response IN ('accepted','declined')) responded, SUM(response='accepted') accepted FROM request_matches WHERE donor_id=? AND response<>'skipped'`,
      [r.donor_id]
    );
    const history = hist.n
      ? 0.5 * (Number(hist.responded) / hist.n) + 0.5 * (Number(hist.accepted) / Math.max(1, Number(hist.responded)))
      : 0.5;
    const eta = trip ? Math.max(0, 1 - trip.minutes / 90) : 0.3;
    const dist = trip ? Math.max(0, 1 - trip.km / 30) : 0.3;
    const compat = r.blood_group === request.blood_group ? 1 : 0.8;
    const active =
      r.usual_active_hour == null
        ? 0.5
        : Math.max(
            0,
            1 - Math.min(Math.abs(r.usual_active_hour - hourNow), 24 - Math.abs(r.usual_active_hour - hourNow)) / 6
          );
    const score =
      etaWeight * eta + 0.2 * dist + 0.2 * history + 0.1 * compat + (0.5 - etaWeight / 2) * active + 0.1 * 1; // +0.1 availability
    scored.push({
      donor_id: r.donor_id,
      user_id: r.user_id,
      name: r.name,
      blood_group: r.blood_group,
      distance_km: trip ? Math.round(trip.km * 10) / 10 : null,
      eta_minutes: trip ? trip.minutes : null,
      eta_source: trip ? trip.source : null,
      score: Math.round(Math.min(1, score / 1.1) * 100),
    });
  }
  return scored.sort((a, b) => b.score - a.score).slice(0, limit);
}

module.exports = { rankDonors, priorityFor, travelMinutes };
