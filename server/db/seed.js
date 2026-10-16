// node db/seed.js : demo users, donors and Learn content. Safe to run again.
require('dotenv').config();
const bcrypt = require('bcryptjs');
const db = require('../src/core/db');
const content = require('./content');

const donors = [
  { group: 'O+', district: 'Chattogram', area: 'Agrabad', lat: 22.3569, lng: 91.7832 },
  { group: 'A+', district: 'Chattogram', area: 'GEC Circle', lat: 22.3475, lng: 91.8123 },
  { group: 'B+', district: 'Chattogram', area: 'Panchlaish', lat: 22.3384, lng: 91.8317 },
  { group: 'O-', district: 'Dhaka', area: 'Dhanmondi', lat: 23.7465, lng: 90.376 },
  { group: 'AB+', district: 'Sylhet', area: 'Zindabazar', lat: 24.8949, lng: 91.8687 },
];

(async () => {
  // Learn section (videos, articles, FAQ)
  await db.query('DELETE FROM awareness_content');
  for (const c of content) {
    await db.query('INSERT INTO awareness_content (kind,title,title_bn,body,body_bn,youtube_id) VALUES (?,?,?,?,?,?)', [
      c.kind,
      c.title,
      c.title_bn,
      c.body || null,
      c.body_bn || null,
      c.youtube_id || null,
    ]);
  }

  const adminHash = await bcrypt.hash('admin123', 10);
  const userHash = await bcrypt.hash('password123', 10);
  await db.query(
    "INSERT IGNORE INTO users (name,username,email,phone,password_hash,role,email_verified,phone_verified) VALUES ('Admin','admin','admin@bdc.test','01900000000',?, 'admin',1,1)",
    [adminHash]
  );
  for (const [i, d] of donors.entries()) {
    const n = i + 1;
    await db.query(
      'INSERT IGNORE INTO users (name,username,email,phone,password_hash,email_verified,phone_verified) VALUES (?,?,?,?,?,1,1)',
      [`Demo Donor ${n}`, `donor${n}`, `donor${n}@bdc.test`, `0180000000${n}`, userHash]
    );
    const [[u]] = await db.query('SELECT user_id FROM users WHERE username=?', [`donor${n}`]);
    await db.query(
      `INSERT INTO donor_profiles (user_id,blood_group,district,area,latitude,longitude,is_available,usual_active_hour)
       VALUES (?,?,?,?,?,?,1,?)
       ON DUPLICATE KEY UPDATE district=VALUES(district), area=VALUES(area)`,
      [u.user_id, d.group, d.district, d.area, d.lat, d.lng, 18 + (i % 4)]
    );
  }
  console.log('Seeded. Admin: admin/admin123, donors: donor1..5/password123');
  process.exit(0);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
