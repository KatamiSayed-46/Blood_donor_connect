// node db/seed.js : demo users, donors, requests, posts and awareness content
require('dotenv').config();
const fs = require('fs');
const path = require('path');
const bcrypt = require('bcryptjs');
const db = require('../src/core/db');

const districts = ['Chittagong', 'Dhaka', 'Sylhet', 'Rajshahi', 'Khulna'];
const groups = ['O+', 'A+', 'B+', 'O-', 'AB+'];
// Chittagong-area coordinates, slightly offset per donor
const coords = [
  [22.3569, 91.7832],
  [22.3475, 91.8123],
  [22.3384, 91.8317],
  [22.37, 91.75],
  [22.39, 91.82],
];

(async () => {
  const sql = fs.readFileSync(path.join(__dirname, 'seed.sql'), 'utf8').replace(/^--.*$/gm, '');
  for (const stmt of sql
    .split(/;\s*\n/)
    .map((s) => s.trim())
    .filter(Boolean))
    await db.query(stmt);
  const adminHash = await bcrypt.hash('admin123', 10);
  const userHash = await bcrypt.hash('password123', 10);
  await db.query(
    "INSERT IGNORE INTO users (name,username,email,phone,password_hash,role,email_verified,phone_verified) VALUES ('Admin','admin','admin@bdc.test','01900000000',?, 'admin',1,1)",
    [adminHash]
  );
  for (let i = 0; i < 5; i++) {
    await db.query(
      'INSERT IGNORE INTO users (name,username,email,phone,password_hash,email_verified,phone_verified) VALUES (?,?,?,?,?,1,1)',
      [`Demo Donor ${i + 1}`, `donor${i + 1}`, `donor${i + 1}@bdc.test`, `0180000000${i + 1}`, userHash]
    );
    const [[u]] = await db.query('SELECT user_id FROM users WHERE username=?', [`donor${i + 1}`]);
    await db.query(
      `INSERT IGNORE INTO donor_profiles (user_id,blood_group,district,area,latitude,longitude,is_available,usual_active_hour) VALUES (?,?,?,?,?,?,1,?)`,
      [u.user_id, groups[i], i < 3 ? 'Chittagong' : districts[i], 'Demo Area', coords[i][0], coords[i][1], 18 + (i % 4)]
    );
  }
  console.log('Seeded. Admin: admin/admin123, donors: donor1..5/password123');
  process.exit(0);
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
