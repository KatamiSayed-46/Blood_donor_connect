require('dotenv').config();
const mysql = require('mysql2/promise');

const pool = mysql.createPool({
  host: process.env.DB_HOST || 'localhost',
  port: Number(process.env.DB_PORT || 3306),
  user: process.env.DB_USER || 'root',
  password: process.env.DB_PASSWORD || 'root',
  database: process.env.DB_NAME || 'blood_donor',
  waitForConnections: true,
  connectionLimit: 10,
  dateStrings: true,
  decimalNumbers: true,
  timezone: '+00:00',
  charset: 'utf8mb4',
});

// All timestamps are stored and returned in UTC; clients convert to local time.
pool.on('connection', (conn) => conn.query("SET time_zone = '+00:00'"));

module.exports = pool;
