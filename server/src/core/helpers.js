const db = require('./db');

const GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

// Standard ABO/Rh red-cell donor -> recipient rules. Used only to FILTER candidates
// logistically; it is not medical advice.
const CAN_DONATE_TO = {
  'O-': GROUPS,
  'O+': ['O+', 'A+', 'B+', 'AB+'],
  'A-': ['A-', 'A+', 'AB-', 'AB+'],
  'A+': ['A+', 'AB+'],
  'B-': ['B-', 'B+', 'AB-', 'AB+'],
  'B+': ['B+', 'AB+'],
  'AB-': ['AB-', 'AB+'],
  'AB+': ['AB+'],
};
const donorGroupsFor = (recipient) => GROUPS.filter((g) => CAN_DONATE_TO[g].includes(recipient));
const RARE = ['O-', 'AB-', 'B-', 'A-', 'AB+'];

function haversineKm(lat1, lon1, lat2, lon2) {
  const rad = (d) => (d * Math.PI) / 180;
  const a =
    Math.sin(rad(lat2 - lat1) / 2) ** 2 +
    Math.cos(rad(lat1)) * Math.cos(rad(lat2)) * Math.sin(rad(lon2 - lon1) / 2) ** 2;
  return 6371 * 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
}

// SQL expression for km distance from (lat,lng) to alias columns.
const distanceSql = (alias = 'd', precision = null) => {
  const lat = precision == null ? `${alias}.latitude` : `ROUND(${alias}.latitude,${precision})`;
  const lng = precision == null ? `${alias}.longitude` : `ROUND(${alias}.longitude,${precision})`;
  return `(6371 * ACOS(LEAST(1, COS(RADIANS(?)) * COS(RADIANS(${lat})) * COS(RADIANS(${lng}) - RADIANS(?)) + SIN(RADIANS(?)) * SIN(RADIANS(${lat})))))`;
};

// Platform reliability metric (NOT a medical suitability score)
async function reliability(donorId) {
  const [[m]] = await db.query(
    `SELECT COUNT(*) notified,
            SUM(response IN ('accepted','declined')) responded,
            SUM(response='accepted') accepted,
            SUM(response='declined') declined,
            AVG(CASE WHEN responded_at IS NOT NULL THEN TIMESTAMPDIFF(MINUTE, notified_at, responded_at) END) avg_min
       FROM request_matches WHERE donor_id=?`,
    [donorId]
  );
  const [[c]] = await db.query('SELECT COUNT(*) n FROM donation_history WHERE donor_id=?', [donorId]);
  const notified = Number(m.notified) || 0;
  const responded = Number(m.responded) || 0;
  const accepted = Number(m.accepted) || 0;
  const responseRate = notified ? responded / notified : null;
  const acceptRate = responded ? accepted / responded : null;
  const avgMin = m.avg_min != null ? Math.round(Number(m.avg_min)) : null;
  const donations = Number(c.n);
  let score = null;
  if (notified || donations) {
    const speed = avgMin == null ? 0.5 : Math.max(0, 1 - avgMin / 60);
    score = Math.round(
      100 * (0.4 * (responseRate ?? 0.5) + 0.3 * (acceptRate ?? 0.5) + 0.15 * speed + 0.15 * Math.min(1, donations / 5))
    );
  }
  return {
    reliability_score: score,
    response_rate: responseRate == null ? null : Math.round(responseRate * 100),
    accepted_requests: accepted,
    declined_requests: Number(m.declined) || 0,
    avg_response_minutes: avgMin,
    successful_donations: donations,
    note: 'Platform reliability metric, not a medical suitability score.',
  };
}

// DB timestamps are UTC strings without a zone ("2026-10-01 11:53:52"); parse them as UTC.
function parseUtc(value) {
  if (value instanceof Date) return value;
  const s = String(value || '')
    .trim()
    .replace(' ', 'T');
  const d = new Date(/(Z|[+-]\d\d:?\d\d)$/.test(s) ? s : `${s}Z`);
  return Number.isNaN(d.getTime()) ? null : d;
}

const bnDigits = (s) => String(s).replace(/\d/g, (d) => '০১২৩৪৫৬৭৮৯'[d]);

// "1 h 25 min" / "১ ঘণ্টা ২৫ মিনিট" remaining time, used in notification text
function timeLeftText(value, lang = 'en') {
  const d = parseUtc(value);
  if (!d) return '';
  const mins = Math.max(0, Math.round((d.getTime() - Date.now()) / 60000));
  const h = Math.floor(mins / 60);
  if (lang === 'bn') return bnDigits(h ? `${h} ঘণ্টা ${mins % 60} মিনিট` : `${mins} মিনিট`);
  return h ? `${h} h ${mins % 60} min` : `${mins} min`;
}

// Hour of day in the app's local time zone (donor activity hours are local)
function localHour(date = new Date()) {
  const tz = process.env.APP_TZ || 'Asia/Dhaka';
  return Number(new Intl.DateTimeFormat('en-GB', { hour: 'numeric', hour12: false, timeZone: tz }).format(date)) % 24;
}

module.exports = {
  bnDigits,
  parseUtc,
  timeLeftText,
  localHour,
  GROUPS,
  CAN_DONATE_TO,
  donorGroupsFor,
  RARE,
  haversineKm,
  distanceSql,
  reliability,
};
