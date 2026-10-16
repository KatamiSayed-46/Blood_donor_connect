const crypto = require('crypto');
const db = require('./db');
const { AppError } = require('./errors');
const { deliver } = require('./delivery');

// One-time passwords for email/phone verification, password reset and passwordless login.
const TTL_MIN = 10; // a code is valid for 10 minutes
const COOLDOWN_SEC = 60; // minimum gap between two codes for the same purpose
const MAX_PER_HOUR = 5; // codes per user and purpose per hour
const MAX_ATTEMPTS = 5; // wrong guesses allowed per code
const LOCK_MIN = 15; // block after too many wrong guesses

// Only a keyed hash is stored, never the code itself.
const hashCode = (userId, purpose, code) =>
  crypto
    .createHmac('sha256', process.env.JWT_SECRET || 'dev-secret')
    .update(`${userId}:${purpose}:${code}`)
    .digest('hex');

const mask = (via, to) =>
  via === 'sms'
    ? `${'*'.repeat(Math.max(0, to.length - 3))}${to.slice(-3)}`
    : to.replace(/^(.{2})[^@]*(@.*)$/, (_m, a, b) => `${a}***${b}`);

async function lockedFor(userId, purpose) {
  const [[r]] = await db.query(
    `SELECT TIMESTAMPDIFF(SECOND, NOW(), DATE_ADD(MAX(locked_at), INTERVAL ? MINUTE)) secs
       FROM otp_codes WHERE user_id=? AND channel=? AND locked_at IS NOT NULL`,
    [LOCK_MIN, userId, purpose]
  );
  return r.secs != null && r.secs > 0 ? r.secs : 0;
}

/**
 * Creates and sends a code. [via] is 'email' or 'sms'.
 * Returns { via, sent_to, retry_after, dev_code? } where dev_code is only present in demo mode.
 */
async function issueOtp(user, purpose, via, { newDestination = false } = {}) {
  const locked = await lockedFor(user.user_id, purpose);
  if (locked) throw new AppError('Too many wrong attempts. Try again later.', 429, { retry_after: locked });

  const [[recent]] = await db.query(
    `SELECT TIMESTAMPDIFF(SECOND, MAX(created_at), NOW()) ago,
            SUM(created_at > DATE_SUB(NOW(), INTERVAL 1 HOUR)) last_hour
       FROM otp_codes WHERE user_id=? AND channel=?`,
    [user.user_id, purpose]
  );
  // A changed email/phone gets its code right away; the hourly limit still applies.
  if (!newDestination && recent.ago != null && recent.ago < COOLDOWN_SEC) {
    throw new AppError('Please wait before requesting another code', 429, { retry_after: COOLDOWN_SEC - recent.ago });
  }
  if (Number(recent.last_hour) >= MAX_PER_HOUR) {
    throw new AppError('Too many codes requested. Try again later.', 429, { retry_after: 3600 });
  }

  const code = String(crypto.randomInt(0, 1000000)).padStart(6, '0');
  // Only the newest code is valid
  await db.query('UPDATE otp_codes SET used=1 WHERE user_id=? AND channel=? AND used=0', [user.user_id, purpose]);
  const [ins] = await db.query(
    'INSERT INTO otp_codes (user_id,channel,code_hash,expires_at) VALUES (?,?,?,DATE_ADD(NOW(), INTERVAL ? MINUTE))',
    [user.user_id, purpose, hashCode(user.user_id, purpose, code), TTL_MIN]
  );
  const to = via === 'sms' ? user.phone : user.email;
  let sent;
  try {
    sent = await deliver(via, to, code, purpose, TTL_MIN);
  } catch (e) {
    await db.query('UPDATE otp_codes SET used=1 WHERE otp_id=?', [ins.insertId]);
    throw e;
  }
  return { via, sent_to: mask(via, to), retry_after: COOLDOWN_SEC, ...(sent.mock && { dev_code: code }) };
}

/** Checks a code; throws AppError when it is wrong, expired, used or locked. */
async function verifyOtp(userId, purpose, code) {
  const locked = await lockedFor(userId, purpose);
  if (locked) throw new AppError('Too many wrong attempts. Try again later.', 429, { retry_after: locked });

  const [[otp]] = await db.query(
    `SELECT otp_id, code_hash, attempts, expires_at > NOW() AS fresh FROM otp_codes
      WHERE user_id=? AND channel=? AND used=0 AND code_hash IS NOT NULL ORDER BY otp_id DESC LIMIT 1`,
    [userId, purpose]
  );
  if (!otp || !otp.fresh) throw new AppError('Invalid or expired code');

  const expected = Buffer.from(otp.code_hash, 'hex');
  const given = Buffer.from(hashCode(userId, purpose, String(code || '').trim()), 'hex');
  if (!crypto.timingSafeEqual(expected, given)) {
    const attempts = otp.attempts + 1;
    if (attempts >= MAX_ATTEMPTS) {
      await db.query('UPDATE otp_codes SET attempts=?, used=1, locked_at=NOW() WHERE otp_id=?', [attempts, otp.otp_id]);
      throw new AppError('Too many wrong attempts. Try again later.', 429, { retry_after: LOCK_MIN * 60 });
    }
    await db.query('UPDATE otp_codes SET attempts=? WHERE otp_id=?', [attempts, otp.otp_id]);
    throw new AppError('Invalid or expired code', 400, { attempts_left: MAX_ATTEMPTS - attempts });
  }
  await db.query('UPDATE otp_codes SET used=1 WHERE otp_id=?', [otp.otp_id]);
}

module.exports = { issueOtp, verifyOtp, TTL_MIN, COOLDOWN_SEC, MAX_ATTEMPTS };
