const express = require('express');
const PDFDocument = require('pdfkit');
const db = require('../../core/db');
const { verifyToken } = require('../../core/auth');
const { renderPdf: renderCrystalPdf } = require('../../core/crystalReports');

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

const REQUEST_STATUSES = [
  'OPEN',
  'MATCHING',
  'DONOR_ACCEPTED',
  'DONOR_ON_WAY',
  'DONATION_COMPLETED',
  'REQUEST_COMPLETED',
  'CANCELLED',
];
const BLOOD_GROUPS = ['A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-'];

const REPORTS = {
  'requests-by-blood-group': {
    title: 'Blood Requests by Blood Group',
    select: 'SELECT r.blood_group AS "Blood group", COUNT(*) AS "Requests" FROM blood_requests r',
    dateColumn: 'DATE(r.created_at)',
    groupColumn: 'r.blood_group',
    statusColumn: 'r.status',
    suffix: 'GROUP BY r.blood_group ORDER BY 2 DESC',
  },
  'requests-by-district': {
    title: 'Requests by District',
    select: 'SELECT r.district AS "District", COUNT(*) AS "Requests" FROM blood_requests r',
    dateColumn: 'DATE(r.created_at)',
    groupColumn: 'r.blood_group',
    statusColumn: 'r.status',
    suffix: 'GROUP BY r.district ORDER BY 2 DESC',
  },
  'donors-by-blood-group': {
    title: 'Donors by Blood Group',
    select:
      'SELECT d.blood_group AS "Blood group", COUNT(*) AS "Donors" FROM donor_profiles d JOIN users u ON u.user_id=d.user_id',
    dateColumn: 'DATE(u.created_at)',
    groupColumn: 'd.blood_group',
    suffix: 'GROUP BY d.blood_group ORDER BY 2 DESC',
  },
  requests: {
    title: 'Blood Request History',
    select:
      'SELECT r.request_id AS "Request", r.blood_group AS "Blood group", r.patient_name AS "Patient", r.details AS "Request information", r.hospital AS "Hospital", r.district AS "Location", r.status AS "Status", DATE(r.created_at) AS "Request date" FROM blood_requests r',
    dateColumn: 'DATE(r.created_at)',
    groupColumn: 'r.blood_group',
    statusColumn: 'r.status',
    suffix: 'ORDER BY r.created_at DESC',
  },
  'donations-by-month': {
    title: 'Donations by Month',
    select:
      'SELECT DATE_FORMAT(dh.donated_on,\'%Y-%m\') AS "Month", COUNT(*) AS "Donations" FROM donation_history dh JOIN donor_profiles d ON d.donor_id=dh.donor_id',
    dateColumn: 'dh.donated_on',
    groupColumn: 'd.blood_group',
    suffix: 'GROUP BY 1 ORDER BY 1',
  },
  'donations-by-year': {
    title: 'Donations by Year',
    select:
      'SELECT YEAR(dh.donated_on) AS "Year", COUNT(*) AS "Donations" FROM donation_history dh JOIN donor_profiles d ON d.donor_id=dh.donor_id',
    dateColumn: 'dh.donated_on',
    groupColumn: 'd.blood_group',
    suffix: 'GROUP BY 1 ORDER BY 1',
  },
  donations: {
    title: 'Donation History',
    select:
      'SELECT dh.donation_id AS "Donation", u.name AS "Donor", d.blood_group AS "Blood group", dh.donated_on AS "Donation date", COALESCE(dh.hospital,r.hospital,d.address,d.district,"-") AS "Donation location", COALESCE(r.status,"RECORDED") AS "Donation status" FROM donation_history dh JOIN donor_profiles d ON d.donor_id=dh.donor_id JOIN users u ON u.user_id=d.user_id LEFT JOIN blood_requests r ON r.request_id=dh.request_id',
    dateColumn: 'dh.donated_on',
    groupColumn: 'd.blood_group',
    suffix: 'ORDER BY dh.donated_on DESC, dh.donation_id DESC',
  },
  'request-status': {
    title: 'Request Outcomes',
    select: 'SELECT r.status AS "Status", COUNT(*) AS "Requests" FROM blood_requests r',
    dateColumn: 'DATE(r.created_at)',
    groupColumn: 'r.blood_group',
    statusColumn: 'r.status',
    suffix: 'GROUP BY r.status ORDER BY 2 DESC',
  },
  donors: {
    title: 'Donor Report',
    select:
      'SELECT u.name AS "Donor name", d.blood_group AS "Blood group", u.phone AS "Phone", COALESCE(NULLIF(d.address,""), NULLIF(CONCAT_WS(", ",d.area,d.district),""), "-") AS "Location", IF(d.is_available,"Available","Unavailable") AS "Availability", DATE(u.created_at) AS "Registration date" FROM donor_profiles d JOIN users u ON u.user_id=d.user_id',
    dateColumn: 'DATE(u.created_at)',
    groupColumn: 'd.blood_group',
    suffix: 'ORDER BY u.name',
  },
  users: {
    title: 'User Report',
    select:
      'SELECT u.name AS "Name", u.username AS "Username", u.email AS "Email", IF(u.email_verified,"Yes","No") AS "Email verified", DATE(u.created_at) AS "Joined" FROM users u',
    dateColumn: 'DATE(u.created_at)',
    suffix: 'ORDER BY u.user_id',
  },
  'response-time': {
    title: 'Average Donor Response Time',
    select:
      'SELECT ROUND(AVG(TIMESTAMPDIFF(MINUTE, rm.notified_at, rm.responded_at)),1) AS "Average minutes", COUNT(*) AS "Responses" FROM request_matches rm JOIN blood_requests r ON r.request_id=rm.request_id',
    dateColumn: 'DATE(r.created_at)',
    groupColumn: 'r.blood_group',
    statusColumn: 'r.status',
    suffix: '',
    statusExpression: 'r.status',
  },
};

function reportQuery(report, query) {
  const conditions = [];
  const params = [];
  const from = query.from == null ? '' : String(query.from);
  const to = query.to == null ? '' : String(query.to);
  const validDate = (value) => {
    if (!/^\d{4}-\d{2}-\d{2}$/.test(value)) return false;
    const time = Date.parse(`${value}T00:00:00Z`);
    return Number.isFinite(time) && new Date(time).toISOString().slice(0, 10) === value;
  };
  if ((from && !validDate(from)) || (to && !validDate(to))) return { error: 'Dates must use YYYY-MM-DD' };
  if (from && to && from > to) return { error: 'Start date must not be after end date' };
  if (from) {
    conditions.push(`${report.dateColumn}>=?`);
    params.push(from);
  }
  if (to) {
    conditions.push(`${report.dateColumn}<=?`);
    params.push(to);
  }

  const bloodGroup = query.bloodGroup == null ? '' : String(query.bloodGroup);
  if (bloodGroup) {
    if (!BLOOD_GROUPS.includes(bloodGroup)) return { error: 'Invalid blood group' };
    if (report.groupColumn) {
      conditions.push(`${report.groupColumn}=?`);
      params.push(bloodGroup);
    }
  }
  const status = query.status == null ? '' : String(query.status);
  if (status) {
    if (!REQUEST_STATUSES.includes(status)) return { error: 'Invalid status' };
    if (report.statusColumn) {
      conditions.push(`${report.statusExpression || report.statusColumn}=?`);
      params.push(status);
    }
  }

  return {
    sql: `${report.select}${conditions.length ? ` WHERE ${conditions.join(' AND ')}` : ''}${report.suffix ? ` ${report.suffix}` : ''}`,
    params,
  };
}

function addPageNumbers(doc) {
  const range = doc.bufferedPageRange();
  for (let i = range.start; i < range.start + range.count; i++) {
    doc.switchToPage(i);
    doc
      .font('Helvetica')
      .fontSize(8)
      .fillColor('#666666')
      .text(`Page ${i - range.start + 1} of ${range.count}`, 40, doc.page.height - 30, {
        width: doc.page.width - 80,
        align: 'right',
      });
  }
}

function renderReportPdf(res, report, rows, filters) {
  const doc = new PDFDocument({ margin: 40, bufferPages: true, autoFirstPage: true });
  res.setHeader('Content-Type', 'application/pdf');
  res.setHeader('Content-Disposition', `inline; filename="${report.key}.pdf"`);
  doc.pipe(res);

  doc.fillColor('#B71C1C').font('Helvetica-Bold').fontSize(21).text('Blood Donor Connect');
  doc.fillColor('#222222').fontSize(15).text(report.title);
  doc.fillColor('#666666').font('Helvetica').fontSize(9).text(`Generated: ${new Date().toLocaleString()}`).moveDown(0.5);
  const filterText = [
    filters.from && `From: ${filters.from}`,
    filters.to && `To: ${filters.to}`,
    filters.bloodGroup && `Blood group: ${filters.bloodGroup}`,
    filters.status && `Status: ${filters.status}`,
  ].filter(Boolean);
  if (filterText.length) doc.text(filterText.join('  |  ')).moveDown(0.5);

  if (!rows.length) {
    doc.moveDown(1).fillColor('#222222').fontSize(11).text('No records found for the selected filters.');
    addPageNumbers(doc);
    return doc.end();
  }

  const columns = Object.keys(rows[0]);
  const widths = columns.map(() => (doc.page.width - 80) / columns.length);
  const drawRow = (values, header = false) => {
    const heights = values.map((value, i) => doc.heightOfString(String(value ?? '—'), { width: widths[i] - 8 }));
    const height = Math.max(24, Math.max(...heights) + 10);
    if (doc.y + height > doc.page.height - 55) {
      doc.addPage();
      drawRow(columns, true);
    }
    const y = doc.y;
    if (header) doc.save().fillColor('#B71C1C').rect(40, y, doc.page.width - 80, height).fill().restore();
    else if (Math.round((y - 110) / 24) % 2 === 0) doc.save().fillColor('#F8F1F1').rect(40, y, doc.page.width - 80, height).fill().restore();
    values.forEach((value, i) => {
      doc
        .font(header ? 'Helvetica-Bold' : 'Helvetica')
        .fontSize(header ? 8 : 8.5)
        .fillColor(header ? '#FFFFFF' : '#222222')
        .text(String(value ?? '—'), 44 + i * widths[i], y + 5, { width: widths[i] - 8, height: height - 8 });
    });
    doc.y = y + height;
  };
  drawRow(columns, true);
  rows.forEach((row) => drawRow(columns.map((column) => row[column])));
  addPageNumbers(doc);
  doc.end();
}

router.get('/', (_req, res) => res.json(Object.entries(REPORTS).map(([key, r]) => ({ key, title: r.title }))));

router.get('/:key/crystal-pdf', async (req, res) => {
  const rep = REPORTS[req.params.key];
  if (!rep) return res.status(404).json({ error: 'Unknown report' });
  const query = reportQuery(rep, req.query);
  if (query.error) return res.status(400).json({ error: query.error });
  try {
    const pdf = await renderCrystalPdf({
      reportKey: req.params.key,
      filters: {
        ...(req.query.from && { from: req.query.from }),
        ...(req.query.to && { to: req.query.to }),
        ...(req.query.bloodGroup && { bloodGroup: req.query.bloodGroup }),
        ...(req.query.status && { status: req.query.status }),
      },
    });
    res.type('application/pdf').set('Content-Disposition', `inline; filename="${req.params.key}-crystal.pdf"`).send(pdf);
  } catch (error) {
    if (error.code === 'CRYSTAL_NOT_CONFIGURED') {
      return res.status(503).json({ error: 'Crystal Reports service is not configured', code: error.code });
    }
    console.error('Crystal Reports service failed:', error.message);
    res.status(error.status || 502).json({ error: 'Crystal Reports service unavailable', code: error.code || 'CRYSTAL_SERVICE_ERROR' });
  }
});

router.get('/:key', async (req, res) => {
  const rep = REPORTS[req.params.key];
  if (!rep) return res.status(404).json({ error: 'Unknown report' });
  const query = reportQuery(rep, req.query);
  if (query.error) return res.status(400).json({ error: query.error });
  const [rows] = await db.query(query.sql, query.params);
  res.json({ title: rep.title, columns: rows[0] ? Object.keys(rows[0]) : [], rows });
});

router.get('/:key/pdf', async (req, res) => {
  const rep = REPORTS[req.params.key];
  if (!rep) return res.status(404).json({ error: 'Unknown report' });
  const query = reportQuery(rep, req.query);
  if (query.error) return res.status(400).json({ error: query.error });
  const [rows] = await db.query(query.sql, query.params);
  renderReportPdf(res, { key: req.params.key, title: rep.title }, rows, req.query);
});

router.get('/:key/csv', async (req, res) => {
  const rep = REPORTS[req.params.key];
  if (!rep) return res.status(404).json({ error: 'Unknown report' });
  const query = reportQuery(rep, req.query);
  if (query.error) return res.status(400).json({ error: query.error });
  const [rows] = await db.query(query.sql, query.params);
  const cols = rows[0] ? Object.keys(rows[0]) : [];
  const esc = (v) => `"${String(v ?? '').replace(/"/g, '""')}"`;
  res.setHeader('Content-Type', 'text/csv');
  res.setHeader('Content-Disposition', `attachment; filename="${req.params.key}.csv"`);
  res.send([cols.map(esc).join(','), ...rows.map((r) => cols.map((c) => esc(r[c])).join(','))].join('\n'));
});

module.exports = { flag: 'reports', path: 'reports', router, reportQuery, REPORTS };
