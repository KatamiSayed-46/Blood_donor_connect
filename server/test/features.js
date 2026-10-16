// Checks for the "Modify 01" features. Run against a seeded API: node test/features.js
const base = process.env.API || 'http://localhost:4000/api';
const sfx = Date.now().toString().slice(-6);

async function call(method, path, body, token, expectStatus) {
  const r = await fetch(base + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
    body: body ? JSON.stringify(body) : undefined,
  });
  const j = await r.json().catch(() => ({}));
  if (expectStatus ? r.status !== expectStatus : !r.ok) {
    throw new Error(`${method} ${path} -> ${r.status} ${JSON.stringify(j)} (expected ${expectStatus || '2xx'})`);
  }
  return j;
}
const ok = (name, cond) => {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`);
  if (!cond) process.exitCode = 1;
};
const register = (n, phoneTail) =>
  call('POST', '/auth/register', {
    name: `Test ${n}`,
    username: `${n}${sfx}`,
    email: `${n}${sfx}@x.com`,
    phone: `017${sfx}${phoneTail}`,
    password: 'secret1',
  });

(async () => {
  // ---- OTP ----
  const a = await register('ota', '11');
  ok('register sends email and phone codes', !!a.otp.email.dev_code && !!a.otp.phone.dev_code);
  ok(
    'codes are 6 digits and masked destinations',
    /^\d{6}$/.test(a.otp.email.dev_code) && a.otp.phone.sent_to.includes('*')
  );
  const tooSoon = await call('POST', '/auth/resend-otp', { channel: 'email' }, a.token, 429);
  ok('resend has a cooldown', tooSoon.retry_after > 0);
  const wrong = a.otp.email.dev_code === '000000' ? '111111' : '000000';
  let last;
  for (let i = 0; i < 4; i++)
    last = await call('POST', '/auth/verify', { channel: 'email', code: wrong }, a.token, 400);
  ok('wrong code reports attempts left', last.attempts_left === 1);
  const locked = await call('POST', '/auth/verify', { channel: 'email', code: wrong }, a.token, 429);
  ok('5 wrong attempts lock verification', locked.retry_after > 0);
  await call('POST', '/auth/verify', { channel: 'email', code: a.otp.email.dev_code }, a.token, 429);
  ok('even the right code is refused while locked', true);
  await call('POST', '/auth/verify', { channel: 'phone', code: a.otp.phone.dev_code }, a.token);
  await call('POST', '/auth/verify', { channel: 'phone', code: a.otp.phone.dev_code }, a.token, 400);
  ok('a code works only once', true);

  const b = await register('otb', '22');
  const login = await call('POST', '/auth/login-otp/request', { identifier: `otb${sfx}@x.com` });
  ok('login code goes by email', login.via === 'email' && !!login.dev_code);
  const viaCode = await call('POST', '/auth/login-otp/verify', { identifier: `otb${sfx}@x.com`, code: login.dev_code });
  ok('log in with a one-time code', !!viaCode.token && viaCode.user.username === `otb${sfx}`);

  const reset = await call('POST', '/auth/forgot-password', { identifier: `017${sfx}22` });
  ok('reset by phone number goes by SMS', reset.via === 'sms');
  await call('POST', '/auth/reset-password', {
    identifier: `017${sfx}22`,
    code: reset.dev_code,
    newPassword: 'newpass1',
  });
  await call('POST', '/auth/login', { identifier: `otb${sfx}`, password: 'newpass1' });
  ok('password reset works', true);

  // ---- Profile ----
  const me = await call('PUT', '/auth/me', { name: 'Renamed', profile_image: 'http://x/y.jpg' }, b.token);
  ok('profile name and photo update', me.user.name === 'Renamed' && me.user.profile_image === 'http://x/y.jpg');
  const cleared = await call('PUT', '/auth/me', { profile_image: '' }, b.token);
  ok('profile photo can be removed', cleared.user.profile_image === null);
  const newEmail = await call('PUT', '/auth/me', { email: `new${sfx}@x.com` }, b.token);
  ok('changed email must be verified again', newEmail.user.email_verified === false && !!newEmail.otp.email.dev_code);

  // ---- Comments ----
  const post = await call('POST', '/community/posts', { body: 'Comment test' }, a.token);
  const c = await call('POST', `/community/posts/${post.post_id}/comments`, { body: 'first' }, a.token);
  const edited = await call('PUT', `/community/comments/${c.comment_id}`, { body: 'edited' }, a.token);
  ok('author can edit a comment', edited.body === 'edited' && !!edited.edited_at);
  await call('PUT', `/community/comments/${c.comment_id}`, { body: 'hack' }, b.token, 403);
  await call('DELETE', `/community/comments/${c.comment_id}`, null, b.token, 403);
  ok('others cannot edit or delete it', true);
  const admin = await call('POST', '/auth/login', { identifier: 'admin', password: 'admin123' });
  const c2 = await call('POST', `/community/posts/${post.post_id}/comments`, { body: 'second' }, a.token);
  await call('DELETE', `/community/comments/${c2.comment_id}`, null, admin.token);
  await call('DELETE', `/community/comments/${c.comment_id}`, null, a.token);
  const left = await call('GET', `/community/posts/${post.post_id}/comments`, null, a.token);
  ok('author and admin can delete', left.total === 0);

  // ---- Notifications for new requests ----
  const donor = await call('POST', '/auth/login', { identifier: 'donor1', password: 'password123' });
  const before = (await call('GET', '/notifications/unread-count', null, donor.token)).count;
  const req = await call(
    'POST',
    '/requests',
    {
      patient_name: 'N',
      blood_group: 'O+',
      units: 1,
      hospital: 'Notify Test Hospital',
      district: 'Chattogram',
      required_at: new Date(Date.now() + 5 * 3600e3).toISOString().slice(0, 19).replace('T', ' '),
      urgency: 'normal',
    },
    b.token
  );
  await new Promise((r) => setTimeout(r, 500));
  const list = await call('GET', '/notifications?limit=5', null, donor.token);
  const n = list.data.find((x) => x.ref_id === req.request_id && x.type === 'new_request');
  ok('matching donor in the district is notified', !!n);
  ok('notification has Bangla text', !!n && /[ঀ-৿]/.test(n.title_bn));
  const after = (await call('GET', '/notifications/unread-count', null, donor.token)).count;
  ok('unread count goes up', after === before + 1);
  const forMe = await call('GET', '/requests/for-me', null, donor.token);
  ok(
    'request appears under "For me"',
    forMe.some((r) => r.request_id === req.request_id)
  );
  await call('POST', '/notifications/read-all', null, donor.token);
  ok('read-all clears the count', (await call('GET', '/notifications/unread-count', null, donor.token)).count === 0);

  // ---- Assistant language ----
  const bn = await call('POST', '/ai/chat', { messages: [{ role: 'user', content: 'rokto dite parbo ki?' }] }, b.token);
  const en = await call(
    'POST',
    '/ai/chat',
    { messages: [{ role: 'user', content: 'How often can I donate?' }] },
    b.token
  );
  ok('Banglish question gets a Bangla answer', bn.lang === 'bn' && /[ঀ-৿]/.test(bn.reply));
  ok('English question gets an English answer', en.lang === 'en' && !/[ঀ-৿]/.test(en.reply));

  // ---- Learn content ----
  const learn = await call('GET', '/awareness?limit=50');
  const videos = learn.data.filter((x) => x.kind === 'video');
  ok('two videos with Bangla titles', videos.length === 2 && videos.every((v) => v.title_bn && v.youtube_id));
  ok(
    'articles and FAQ in Bangla',
    learn.data.filter((x) => x.kind !== 'video').every((x) => x.body_bn)
  );
  console.log('done');
})().catch((e) => {
  console.error('ERROR', e.message);
  process.exit(1);
});
