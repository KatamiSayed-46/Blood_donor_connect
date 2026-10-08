const express = require('express');
const bcrypt = require('bcryptjs');
const db = require('../../core/db');
const { sign, requireAuth } = require('../../core/auth');

const router = express.Router();
const mock = () => process.env.MOCK_DELIVERY !== 'false';

const publicUser = (u) => ({
  user_id: u.user_id,
  name: u.name,
  username: u.username,
  email: u.email,
  phone: u.phone,
  role: u.role,
  profile_image: u.profile_image,
  email_verified: !!u.email_verified,
  phone_verified: !!u.phone_verified,
});

async function issueOtp(userId, channel) {
  const code = String(Math.floor(100000 + Math.random() * 900000));
  await db.query(
    'INSERT INTO otp_codes (user_id,channel,code,expires_at) VALUES (?,?,?,DATE_ADD(NOW(), INTERVAL 10 MINUTE))',
    [userId, channel, code]
  );
  console.log(`[mock ${channel === 'phone' ? 'sms' : 'email'}] code for user ${userId}: ${code}`);
  return code;
}

async function checkOtp(userId, channel, code) {
  const [rows] = await db.query(
    'SELECT otp_id FROM otp_codes WHERE user_id=? AND channel=? AND code=? AND used=0 AND expires_at>NOW() ORDER BY otp_id DESC LIMIT 1',
    [userId, channel, String(code)]
  );
  if (!rows.length) return false;
  await db.query('UPDATE otp_codes SET used=1 WHERE otp_id=?', [rows[0].otp_id]);
  return true;
}

// Real-time username availability (requirement 4)
router.get('/username-available', async (req, res) => {
  const u = String(req.query.username || '')
    .trim()
    .toLowerCase();
  if (!/^[a-z0-9_]{3,20}$/.test(u))
    return res.json({ available: false, reason: '3-20 chars: letters, numbers, underscore' });
  const [rows] = await db.query('SELECT 1 FROM users WHERE username=?', [u]);
  res.json({ available: rows.length === 0 });
});

router.post('/register', async (req, res) => {
  const { name, username, email, phone, password } = req.body;
  if (!name || !username || !email || !phone || !password)
    return res.status(400).json({ error: 'All fields are required' });
  if (password.length < 6) return res.status(400).json({ error: 'Password must be at least 6 characters' });
  const uname = username.trim().toLowerCase();
  if (!/^[a-z0-9_]{3,20}$/.test(uname)) return res.status(400).json({ error: 'Invalid username' });
  const [dup] = await db.query('SELECT 1 FROM users WHERE username=? OR email=? OR phone=?', [
    uname,
    email.trim().toLowerCase(),
    phone.trim(),
  ]);
  if (dup.length) return res.status(409).json({ error: 'Username, email or phone already registered' });

  const hash = await bcrypt.hash(password, 10);
  const [r] = await db.query('INSERT INTO users (name,username,email,phone,password_hash) VALUES (?,?,?,?,?)', [
    name.trim(),
    uname,
    email.trim().toLowerCase(),
    phone.trim(),
    hash,
  ]);
  const emailCode = await issueOtp(r.insertId, 'email');
  const phoneCode = await issueOtp(r.insertId, 'phone');
  const [[user]] = await db.query('SELECT * FROM users WHERE user_id=?', [r.insertId]);
  res.status(201).json({
    token: sign(user),
    user: publicUser(user),
    ...(mock() && { dev_email_code: emailCode, dev_phone_code: phoneCode }),
  });
});

router.post('/login', async (req, res) => {
  const { identifier, password } = req.body;
  if (!identifier || !password) return res.status(400).json({ error: 'Missing credentials' });
  const id = identifier.trim().toLowerCase();
  const [rows] = await db.query('SELECT * FROM users WHERE username=? OR email=? OR phone=?', [
    id,
    id,
    identifier.trim(),
  ]);
  const user = rows[0];
  if (!user || !(await bcrypt.compare(password, user.password_hash)))
    return res.status(401).json({ error: 'Invalid username or password' });
  if (user.is_suspended) return res.status(403).json({ error: 'Account suspended' });
  res.json({ token: sign(user), user: publicUser(user) });
});

// JWT is stateless; logout is handled client-side by discarding the token.
router.post('/logout', requireAuth, (_req, res) => res.json({ ok: true }));

router.get('/me', requireAuth, async (req, res) => {
  const [[user]] = await db.query('SELECT * FROM users WHERE user_id=?', [req.user.id]);
  if (!user) return res.status(404).json({ error: 'User not found' });
  res.json(publicUser(user));
});

router.put('/me', requireAuth, async (req, res) => {
  const { name, profile_image } = req.body;
  await db.query('UPDATE users SET name=COALESCE(?,name), profile_image=COALESCE(?,profile_image) WHERE user_id=?', [
    name || null,
    profile_image || null,
    req.user.id,
  ]);
  const [[user]] = await db.query('SELECT * FROM users WHERE user_id=?', [req.user.id]);
  res.json(publicUser(user));
});

router.post('/resend-otp', requireAuth, async (req, res) => {
  const channel = req.body.channel === 'phone' ? 'phone' : 'email';
  const code = await issueOtp(req.user.id, channel);
  res.json({ ok: true, ...(mock() && { dev_code: code }) });
});

router.post('/verify', requireAuth, async (req, res) => {
  const { channel, code } = req.body;
  if (!['email', 'phone'].includes(channel)) return res.status(400).json({ error: 'Invalid channel' });
  if (!(await checkOtp(req.user.id, channel, code))) return res.status(400).json({ error: 'Invalid or expired code' });
  await db.query(`UPDATE users SET ${channel}_verified=1 WHERE user_id=?`, [req.user.id]);
  const [[user]] = await db.query('SELECT * FROM users WHERE user_id=?', [req.user.id]);
  res.json({ ok: true, user: publicUser(user) });
});

router.post('/forgot-password', async (req, res) => {
  const id = String(req.body.identifier || '')
    .trim()
    .toLowerCase();
  const [rows] = await db.query('SELECT user_id FROM users WHERE email=? OR username=?', [id, id]);
  // Same response whether or not the account exists
  let code;
  if (rows.length) code = await issueOtp(rows[0].user_id, 'reset');
  res.json({ ok: true, ...(mock() && code && { dev_code: code }) });
});

router.post('/reset-password', async (req, res) => {
  const { identifier, code, newPassword } = req.body;
  const id = String(identifier || '')
    .trim()
    .toLowerCase();
  const [rows] = await db.query('SELECT user_id FROM users WHERE email=? OR username=?', [id, id]);
  if (!rows.length || !newPassword || newPassword.length < 6 || !(await checkOtp(rows[0].user_id, 'reset', code)))
    return res.status(400).json({ error: 'Invalid code or password' });
  await db.query('UPDATE users SET password_hash=? WHERE user_id=?', [
    await bcrypt.hash(newPassword, 10),
    rows[0].user_id,
  ]);
  res.json({ ok: true });
});

module.exports = { flag: 'auth', path: 'auth', router };
