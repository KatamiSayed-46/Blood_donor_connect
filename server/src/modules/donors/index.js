const express = require('express');
const PDFDocument = require('pdfkit');
const db = require('../../core/db');
const { requireAuth } = require('../../core/auth');
const { GROUPS, reliability } = require('../../core/helpers');

const router = express.Router();

// Reference interval only; the app tracks dates and does not decide medical eligibility.
const REVIEW_AFTER_DAYS = 120; // about 4 months, common guidance in Bangladesh

router.get('/me', requireAuth, async (req, res) => {
  const [rows] = await db.query('SELECT * FROM donor_profiles WHERE user_id=?', [req.user.id]);
  if (!rows.length) return res.json(null);
  res.json({ ...rows[0], ...(await reliability(rows[0].donor_id)) });
});

router.put('/me', requireAuth, async (req, res) => {
  const b = req.body;
  if (!GROUPS.includes(b.blood_group)) return res.status(400).json({ error: 'Valid blood group required' });
  if (!b.district) return res.status(400).json({ error: 'District required' });
  const vals = [
    b.blood_group,
    b.date_of_birth || null,
    b.gender || null,
    b.district,
    b.area || null,
    b.address || null,
    b.latitude ?? null,
    b.longitude ?? null,
    b.last_donation_date || null,
    b.is_available === false ? 0 : 1,
    b.is_rare_network ? 1 : 0,
    b.usual_active_hour ?? null,
  ];
  await db.query(
    `INSERT INTO donor_profiles (user_id,blood_group,date_of_birth,gender,district,area,address,latitude,longitude,last_donation_date,is_available,is_rare_network,usual_active_hour)
     VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?)
     ON DUPLICATE KEY UPDATE blood_group=VALUES(blood_group),date_of_birth=VALUES(date_of_birth),gender=VALUES(gender),
       district=VALUES(district),area=VALUES(area),address=VALUES(address),latitude=VALUES(latitude),longitude=VALUES(longitude),
       last_donation_date=VALUES(last_donation_date),is_available=VALUES(is_available),is_rare_network=VALUES(is_rare_network),
       usual_active_hour=VALUES(usual_active_hour)`,
    [req.user.id, ...vals]
  );
  const [[row]] = await db.query('SELECT * FROM donor_profiles WHERE user_id=?', [req.user.id]);
  res.json(row);
});

router.put('/me/availability', requireAuth, async (req, res) => {
  const [r] = await db.query('UPDATE donor_profiles SET is_available=? WHERE user_id=?', [
    req.body.available ? 1 : 0,
    req.user.id,
  ]);
  if (!r.affectedRows) return res.status(404).json({ error: 'Create donor profile first' });
  res.json({ ok: true, available: !!req.body.available });
});

router.post('/me/donations', requireAuth, async (req, res) => {
  const [[d]] = await db.query('SELECT donor_id FROM donor_profiles WHERE user_id=?', [req.user.id]);
  if (!d) return res.status(404).json({ error: 'Create donor profile first' });
  const date = req.body.donated_on || new Date().toISOString().slice(0, 10);
  await db.query(
    'INSERT INTO donation_history (donor_id,request_id,donated_on,hospital,reported_by) VALUES (?,?,?,?,?)',
    [d.donor_id, req.body.request_id || null, date, req.body.hospital || null, req.user.id]
  );
  await db.query(
    'UPDATE donor_profiles SET last_donation_date=GREATEST(COALESCE(last_donation_date,?),?) WHERE donor_id=?',
    [date, date, d.donor_id]
  );
  res.status(201).json({ ok: true });
});

async function donationRows(userId) {
  const [rows] = await db.query(
    `SELECT h.*, d.blood_group, u.name AS donor_name,
            r.patient_name AS recipient_name, r.blood_group AS requested_blood_group,
            r.hospital AS request_hospital, r.district AS request_district
       FROM donation_history h
       JOIN donor_profiles d ON d.donor_id=h.donor_id
       JOIN users u ON u.user_id=d.user_id
       LEFT JOIN blood_requests r ON r.request_id=h.request_id
      WHERE d.user_id=? ORDER BY h.donated_on DESC, h.donation_id DESC`,
    [userId]
  );
  return rows;
}

router.get('/me/donations', requireAuth, async (req, res) => {
  const rows = await donationRows(req.user.id);
  res.json(rows);
});

router.get('/me/donations/pdf', requireAuth, async (req, res) => {
  const rows = await donationRows(req.user.id);
  const doc = new PDFDocument({ margin: 40 });
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader('Content-Disposition', 'inline; filename="donation_history.pdf"');
  doc.pipe(res);
  doc.fontSize(20).fillColor('#B71C1C').text('Blood Donor Connect');
  doc.fontSize(14).fillColor('#000').text('Donation History');
  doc.fontSize(9).fillColor('#666').text(`Generated ${new Date().toLocaleString()}`).moveDown();
  if (!rows.length) {
    doc.fontSize(11).fillColor('#000').text('No donation records yet.');
  } else {
    doc.fontSize(11).fillColor('#000').text(`Donor: ${rows[0].donor_name || '—'}`);
    doc.text(`Blood group: ${rows[0].blood_group || '—'}`).moveDown();
    for (const row of rows) {
      if (doc.y > doc.page.height - 150) doc.addPage();
      doc.font('Helvetica-Bold').fontSize(12).text(`Donation #${row.donation_id}`);
      doc.font('Helvetica').fontSize(10);
      doc.text(`Date: ${String(row.donated_on).slice(0, 10)}`);
      doc.text(`Recipient: ${row.recipient_name || 'Not linked to a blood request'}`);
      if (row.requested_blood_group) doc.text(`Requested blood group: ${row.requested_blood_group}`);
      doc.text(`Hospital: ${row.hospital || row.request_hospital || 'Not recorded'}`);
      if (row.request_district) doc.text(`District: ${row.request_district}`);
      if (row.request_id) doc.text(`Request: #${row.request_id}`);
      doc.moveDown();
    }
  }
  doc.end();
});

// Donation cycle tracker: dates only
router.get('/me/cycle', requireAuth, async (req, res) => {
  const [[d]] = await db.query('SELECT last_donation_date FROM donor_profiles WHERE user_id=?', [req.user.id]);
  if (!d?.last_donation_date) return res.json({ last_donation_date: null, review_date: null });
  const last = new Date(d.last_donation_date);
  const review = new Date(last.getTime() + REVIEW_AFTER_DAYS * 86400000);
  res.json({
    last_donation_date: d.last_donation_date,
    review_date: review.toISOString().slice(0, 10),
    days_remaining: Math.max(0, Math.ceil((review - Date.now()) / 86400000)),
    disclaimer: 'Reference date only. Please follow your hospital or blood bank guidance for donation eligibility.',
  });
});

// Impact dashboard
router.get('/me/impact', requireAuth, async (req, res) => {
  const [[d]] = await db.query('SELECT donor_id FROM donor_profiles WHERE user_id=?', [req.user.id]);
  if (!d) return res.json({ donations: 0 });
  const rel = await reliability(d.donor_id);
  res.json({
    donations: rel.successful_donations,
    emergency_responses: rel.accepted_requests,
    avg_response_minutes: rel.avg_response_minutes,
    reliability_score: rel.reliability_score,
  });
});

router.get('/:id', requireAuth, async (req, res) => {
  const [rows] = await db.query(
    `SELECT d.donor_id,d.user_id,d.blood_group,d.district,d.area,d.is_available,d.last_donation_date,
            u.name,u.username,u.profile_image,u.email_verified,u.phone_verified,
            (SELECT ROUND(AVG(stars),1) FROM ratings WHERE target_type='donor' AND target_id=u.user_id) rating,
            (SELECT COUNT(*) FROM ratings WHERE target_type='donor' AND target_id=u.user_id) rating_count
       FROM donor_profiles d JOIN users u ON u.user_id=d.user_id WHERE d.donor_id=?`,
    [req.params.id]
  );
  if (!rows.length) return res.status(404).json({ error: 'Donor not found' });
  res.json({ ...rows[0], ...(await reliability(rows[0].donor_id)) });
});

module.exports = { flag: 'donors', path: 'donors', router };
