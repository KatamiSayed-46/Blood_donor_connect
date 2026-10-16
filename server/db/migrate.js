require('dotenv').config();
const fs = require('fs');
const path = require('path');
const mysql = require('mysql2/promise');

async function connect() {
  for (let i = 0; i < 30; i++) {
    try {
      return await mysql.createConnection({
        host: process.env.DB_HOST || 'localhost',
        port: Number(process.env.DB_PORT || 3306),
        user: process.env.DB_USER || 'root',
        password: process.env.DB_PASSWORD || 'root',
        multipleStatements: true,
      });
    } catch (e) {
      await new Promise((r) => setTimeout(r, 2000));
    }
  }
  throw new Error('MySQL not reachable');
}

(async () => {
  const db = process.env.DB_NAME || 'blood_donor';
  const conn = await connect();
  await conn.query(`CREATE DATABASE IF NOT EXISTS \`${db}\``);
  await conn.query(`USE \`${db}\``);
  await conn.query(fs.readFileSync(path.join(__dirname, 'schema.sql'), 'utf8'));
  // Changes after the first release. Each step is safe to run again.
  const steps = [
    'ALTER TABLE awareness_content ADD COLUMN title_bn VARCHAR(200) NULL AFTER title',
    'ALTER TABLE awareness_content ADD COLUMN body_bn TEXT NULL AFTER body',
    // Secure OTPs: hashed codes, attempt limits, lockout, passwordless login
    "ALTER TABLE otp_codes MODIFY channel ENUM('email','phone','reset','login') NOT NULL",
    'ALTER TABLE otp_codes MODIFY code VARCHAR(10) NULL',
    'ALTER TABLE otp_codes ADD COLUMN code_hash CHAR(64) NULL AFTER code',
    'ALTER TABLE otp_codes ADD COLUMN attempts TINYINT NOT NULL DEFAULT 0 AFTER code_hash',
    'ALTER TABLE otp_codes ADD COLUMN locked_at DATETIME NULL',
    'ALTER TABLE otp_codes ADD COLUMN created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP',
    'ALTER TABLE otp_codes ADD INDEX idx_otp (user_id, channel, created_at)',
    'UPDATE otp_codes SET used=1, code=NULL WHERE code IS NOT NULL', // drop old plaintext codes
    // Bangla notification text, edited comments
    'ALTER TABLE notifications ADD COLUMN title_bn VARCHAR(200) NULL AFTER title',
    'ALTER TABLE notifications ADD COLUMN body_bn VARCHAR(500) NULL AFTER body',
    'ALTER TABLE comments ADD COLUMN edited_at DATETIME NULL',
  ];
  // Official district spellings (all 64 districts are now selectable)
  const renamed = {
    Chittagong: 'Chattogram',
    Comilla: 'Cumilla',
    Barisal: 'Barishal',
    Jessore: 'Jashore',
    Bogra: 'Bogura',
  };
  for (const [from, to] of Object.entries(renamed)) {
    steps.push(`UPDATE donor_profiles SET district='${to}' WHERE district='${from}'`);
    steps.push(`UPDATE blood_requests SET district='${to}' WHERE district='${from}'`);
  }
  const ignorable = new Set(['ER_DUP_FIELDNAME', 'ER_DUP_KEYNAME']);
  for (const sql of steps) {
    try {
      await conn.query(sql);
    } catch (e) {
      if (!ignorable.has(e.code)) throw e;
    }
  }
  console.log('Schema applied.');
  await conn.end();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
