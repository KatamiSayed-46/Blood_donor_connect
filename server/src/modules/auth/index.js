const express = require('express');
const bcrypt = require('bcryptjs');
const db = require('../../core/db');
const { sign, requireAuth } = require('../../core/auth');
const { AppError } = require('../../core/errors');
const { issueOtp, verifyOtp } = require('../../core/otp');

const router = express.Router();

const USERNAME = /^[a-z0-9_]{3,20}$/;
const EMAIL = /^[^@\s]+@[^@\s]+\.[^@\s]+$/;
const PHONE = /^(\+?88)?01[3-9]\d{8}$/;
const isPhone = (s) => PHONE.test(String(s || '').trim());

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

const getUser = async (id) => (await db.query('SELECT * FROM users WHERE user_id=?', [id]))[0][0];

async function findByIdentifier(identifier) {
  const raw = String(identifier || '').trim();
  const id = raw.toLowerCase();
  const [rows] = await db.query('SELECT * FROM users WHERE username=? OR email=? OR phone=? LIMIT 1', [id, id, raw]);
  return rows[0];
}

// OTP purposes: email / phone (verification), reset (password), login (passwordless)
const viaFor = (purpose, identifier) =>
  purpose === 'phone' || ((purpose === 'reset' || purpose === 'login') && isPhone(identifier)) ? 'sms' : 'email';

// Real-time username availability (requirement 4)
router.get('/username-available', async (req, res) => {
  const u = String(req.query.username || '')
    .trim()
    .toLowerCase();
  if (!USERNAME.test(u)) return res.json({ available: false, reason: '3-20 chars: letters, numbers, underscore' });
  const [rows] = await db.query('SELECT 1 FROM users WHERE username=?', [u]);
  res.json({ available: rows.length === 0 });
});

router.post('/register', async (req, res) => {
  const { name, username, email, phone, password } = req.body;
  if (!name || !username || !email || !phone || !password)
    return res.status(400).json({ error: 'All fields are required' });
  if (password.length < 6) return res.status(400).json({ error: 'Password must be at least 6 characters' });
  const uname = username.trim().toLowerCase();
  if (!USERNAME.test(uname)) return res.status(400).json({ error: 'Invalid username' });
  if (!EMAIL.test(email.trim())) return res.status(400).json({ error: 'Invalid email' });
  if (!PHONE.test(phone.trim())) return res.status(400).json({ error: 'Invalid phone number' });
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
  const user = await getUser(r.insertId);
  const otp = {};
  for (const purpose of ['email', 'phone']) {
    try {
      otp[purpose] = await issueOtp(user, purpose, viaFor(purpose));
    } catch (e) {
      otp[purpose] = { error: e.message };
    }
  }
  res.status(201).json({ token: sign(user), user: publicUser(user), otp });
});

router.post('/login', async (req, res) => {
  const { identifier, password } = req.body;
  if (!identifier || !password) return res.status(400).json({ error: 'Missing credentials' });
  const user = await findByIdentifier(identifier);
  if (!user || !(await bcrypt.compare(password, user.password_hash)))
    return res.status(401).json({ error: 'Invalid username or password' });
  if (user.is_suspended) return res.status(403).json({ error: 'Account suspended' });
  res.json({ token: sign(user), user: publicUser(user) });
});

// Passwordless login: a one-time code to the registered email (or phone, if the identifier is a phone number)
router.post('/login-otp/request', async (req, res) => {
  const identifier = String(req.body.identifier || '').trim();
  if (!identifier) return res.status(400).json({ error: 'Missing credentials' });
  const user = await findByIdentifier(identifier);
  if (!user) return res.status(404).json({ error: 'No account found' });
  if (user.is_suspended) return res.status(403).json({ error: 'Account suspended' });
  res.json(await issueOtp(user, 'login', viaFor('login', identifier)));
});

router.post('/login-otp/verify', async (req, res) => {
  const user = await findByIdentifier(req.body.identifier);
  if (!user) return res.status(400).json({ error: 'Invalid or expired code' });
  await verifyOtp(user.user_id, 'login', req.body.code);
  if (user.is_suspended) return res.status(403).json({ error: 'Account suspended' });
  res.json({ token: sign(user), user: publicUser(user) });
});

// JWT is stateless; logout is handled client-side by discarding the token.
router.post('/logout', requireAuth, (_req, res) => res.json({ ok: true }));

router.get('/me', requireAuth, async (req, res) => {
  const user = await getUser(req.user.id);
  if (!user) return res.status(404).json({ error: 'User not found' });
  res.json(publicUser(user));
});

// Update name, photo, email or phone. A changed email/phone must be verified again.
router.put('/me', requireAuth, async (req, res) => {
  const b = req.body;
  const user = await getUser(req.user.id);
  if (!user) return res.status(404).json({ error: 'User not found' });
  const sets = [];
  const vals = [];
  const changed = [];

  if (typeof b.name === 'string') {
    if (!b.name.trim()) return res.status(400).json({ error: 'Name is required' });
    sets.push('name=?');
    vals.push(b.name.trim().slice(0, 100));
  }
  if ('profile_image' in b) {
    sets.push('profile_image=?');
    vals.push(b.profile_image || null);
  }
  if (typeof b.email === 'string' && b.email.trim().toLowerCase() !== user.email) {
    const email = b.email.trim().toLowerCase();
    if (!EMAIL.test(email)) return res.status(400).json({ error: 'Invalid email' });
    const [dup] = await db.query('SELECT 1 FROM users WHERE email=? AND user_id<>?', [email, user.user_id]);
    if (dup.length) return res.status(409).json({ error: 'Username, email or phone already registered' });
    sets.push('email=?', 'email_verified=0');
    vals.push(email);
    changed.push('email');
  }
  if (typeof b.phone === 'string' && b.phone.trim() !== user.phone) {
    const phone = b.phone.trim();
    if (!PHONE.test(phone)) return res.status(400).json({ error: 'Invalid phone number' });
    const [dup] = await db.query('SELECT 1 FROM users WHERE phone=? AND user_id<>?', [phone, user.user_id]);
    if (dup.length) return res.status(409).json({ error: 'Username, email or phone already registered' });
    sets.push('phone=?', 'phone_verified=0');
    vals.push(phone);
    changed.push('phone');
  }
  if (sets.length) await db.query(`UPDATE users SET ${sets.join(', ')} WHERE user_id=?`, [...vals, user.user_id]);

  const updated = await getUser(user.user_id);
  const otp = {};
  for (const purpose of changed) {
    try {
      otp[purpose] = await issueOtp(updated, purpose, viaFor(purpose), { newDestination: true });
    } catch (e) {
      otp[purpose] = { error: e.message };
    }
  }
  res.json({ user: publicUser(updated), otp });
});

router.post('/resend-otp', requireAuth, async (req, res) => {
  const purpose = req.body.channel === 'phone' ? 'phone' : 'email';
  const user = await getUser(req.user.id);
  res.json(await issueOtp(user, purpose, viaFor(purpose)));
});

router.post('/verify', requireAuth, async (req, res) => {
  const { channel, code } = req.body;
  if (!['email', 'phone'].includes(channel)) return res.status(400).json({ error: 'Invalid channel' });
  await verifyOtp(req.user.id, channel, code);
  await db.query(`UPDATE users SET ${channel}_verified=1 WHERE user_id=?`, [req.user.id]);
  res.json({ ok: true, user: publicUser(await getUser(req.user.id)) });
});

// Password reset: the code goes to the email, or by SMS when the identifier is a phone number.
router.post('/forgot-password', async (req, res) => {
  const identifier = String(req.body.identifier || '').trim();
  const user = await findByIdentifier(identifier);
  if (!user) return res.status(404).json({ error: 'No account found' });
  res.json(await issueOtp(user, 'reset', viaFor('reset', identifier)));
});

router.post('/reset-password', async (req, res) => {
  const { identifier, code, newPassword } = req.body;
  if (!newPassword || newPassword.length < 6)
    return res.status(400).json({ error: 'Password must be at least 6 characters' });
  const user = await findByIdentifier(identifier);
  if (!user) throw new AppError('Invalid or expired code');
  await verifyOtp(user.user_id, 'reset', code);
  await db.query('UPDATE users SET password_hash=? WHERE user_id=?', [
    await bcrypt.hash(newPassword, 10),
    user.user_id,
  ]);
  res.json({ ok: true });
});

module.exports = { flag: 'auth', path: 'auth', router };
