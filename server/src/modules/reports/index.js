const express = require('express');
const PDFDocument = require('pdfkit');
const db = require('../../core/db');
const { verifyToken } = require('../../core/auth');

const router = express.Router();

// Admin only. Accepts Authorization header or ?token= so reports can be opened/downloaded from a link.
router.use((req, res, next) => {
  try {
    const t = (req.headers.authorization || '').replace('Bearer ', '') || req.query.token;
    req.user = verifyToken(t);
    if (req.user.role !== 'admin') return res.status(403).json({ error: 'Admin only' });
    next();
  } catch {
    res.status(401).json({ error: 'Not authenticated' });
  }
});

const REPORTS = {
  'requests-by-blood-group': {
    title: 'Blood Requests by Blood Group',
    sql: 'SELECT blood_group AS "Blood group", COUNT(*) AS "Requests" FROM blood_requests GROUP BY blood_group ORDER BY 2 DESC',
  },
  'requests-by-district': {
    title: 'Requests by District',
    sql: 'SELECT district AS "District", COUNT(*) AS "Requests" FROM blood_requests GROUP BY district ORDER BY 2 DESC',
  },
  'donations-by-month': {
    title: 'Donations by Month',
    sql: 'SELECT DATE_FORMAT(donated_on,\'%Y-%m\') AS "Month", COUNT(*) AS "Donations" FROM donation_history GROUP BY 1 ORDER BY 1',
  },
  'request-status': {
    title: 'Request Outcomes',
    sql: 'SELECT status AS "Status", COUNT(*) AS "Requests" FROM blood_requests GROUP BY status ORDER BY 2 DESC',
  },
  donors: {
    title: 'Donor Report',
    sql: 'SELECT u.name AS "Name", d.blood_group AS "Group", d.district AS "District", IF(d.is_available,"Yes","No") AS "Available", COALESCE(d.last_donation_date,"-") AS "Last donation" FROM donor_profiles d JOIN users u ON u.user_id=d.user_id ORDER BY u.name',
  },
  users: {
    title: 'User Report',
    sql: 'SELECT name AS "Name", username AS "Username", email AS "Email", IF(email_verified,"Yes","No") AS "Email verified", DATE(created_at) AS "Joined" FROM users ORDER BY user_id',
  },
  'response-time': {
    title: 'Average Donor Response Time',
    sql: 'SELECT ROUND(AVG(TIMESTAMPDIFF(MINUTE, notified_at, responded_at)),1) AS "Average minutes", COUNT(*) AS "Responses" FROM request_matches WHERE responded_at IS NOT NULL',
  },
};

router.get('/', (_req, res) => res.json(Object.entries(REPORTS).map(([key, r]) => ({ key, title: r.title }))));

router.get('/:key', async (req, res) => {
  const rep = REPORTS[req.params.key];
  if (!rep) return res.status(404).json({ error: 'Unknown report' });
  const [rows] = await db.query(rep.sql);
  res.json({ title: rep.title, columns: rows[0] ? Object.keys(rows[0]) : [], rows });
});

router.get('/:key/pdf', async (req, res) => {
  const rep = REPORTS[req.params.key];
  if (!rep) return res.status(404).json({ error: 'Unknown report' });
  const [rows] = await db.query(rep.sql);
  const cols = rows[0] ? Object.keys(rows[0]) : [];
  const doc = new PDFDocument({ margin: 40 });
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader('Content-Disposition', `inline; filename="${req.params.key}.pdf"`);
  doc.pipe(res);
  doc.fontSize(20).fillColor('#B71C1C').text('Blood Donor Connect');
  doc.fontSize(14).fillColor('#000').text(rep.title);
  doc.fontSize(9).fillColor('#666').text(`Generated ${new Date().toLocaleString()}`).moveDown();
  const w = (doc.page.width - 80) / Math.max(1, cols.length);
  const row = (vals, bold) => {
    const y = doc.y;
    if (y > doc.page.height - 70) doc.addPage();
    const yy = doc.y;
    doc
      .font(bold ? 'Helvetica-Bold' : 'Helvetica')
      .fontSize(10)
      .fillColor('#000');
    vals.forEach((v, i) => doc.text(String(v ?? ''), 40 + i * w, yy, { width: w - 6 }));
    doc.y = yy + 16;
  };
  row(cols, true);
  rows.forEach((r) => row(cols.map((c) => r[c])));
  if (!rows.length) doc.text('No data.');
  doc.end();
});

router.get('/:key/csv', async (req, res) => {
  const rep = REPORTS[req.params.key];
  if (!rep) return res.status(404).json({ error: 'Unknown report' });
  const [rows] = await db.query(rep.sql);
  const cols = rows[0] ? Object.keys(rows[0]) : [];
  const esc = (v) => `"${String(v ?? '').replace(/"/g, '""')}"`;
  res.setHeader('Content-Type', 'text/csv');
  res.setHeader('Content-Disposition', `attachment; filename="${req.params.key}.csv"`);
  res.send([cols.map(esc).join(','), ...rows.map((r) => cols.map((c) => esc(r[c])).join(','))].join('\n'));
});

module.exports = { flag: 'reports', path: 'reports', router };
