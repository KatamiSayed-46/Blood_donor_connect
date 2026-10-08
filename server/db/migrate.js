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
  // Columns added after the first release (ignored when they already exist)
  const alters = [
    'ALTER TABLE awareness_content ADD COLUMN title_bn VARCHAR(200) NULL AFTER title',
    'ALTER TABLE awareness_content ADD COLUMN body_bn TEXT NULL AFTER body',
  ];
  for (const sql of alters) {
    try {
      await conn.query(sql);
    } catch (e) {
      if (e.code !== 'ER_DUP_FIELDNAME') throw e;
    }
  }
  console.log('Schema applied.');
  if (process.argv.includes('--seed')) {
    await conn.query(fs.readFileSync(path.join(__dirname, 'seed.sql'), 'utf8'));
    console.log('Seed data applied.');
  }
  await conn.end();
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
