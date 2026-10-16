// Smoke test: node test/smoke.js  (API must be running on :4000)
const base = process.env.API || 'http://localhost:4000/api';
const suffix = Date.now().toString().slice(-6);

async function call(method, path, body, token) {
  const r = await fetch(base + path, {
    method,
    headers: { 'Content-Type': 'application/json', ...(token && { Authorization: `Bearer ${token}` }) },
    body: body ? JSON.stringify(body) : undefined,
  });
  const j = await r.json().catch(() => ({}));
  if (!r.ok) throw new Error(`${method} ${path} -> ${r.status} ${JSON.stringify(j)}`);
  return j;
}
const ok = (name, cond) => {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${name}`);
  if (!cond) process.exitCode = 1;
};

(async () => {
  const a = await call('POST', '/auth/register', {
    name: 'Req',
    username: `req${suffix}`,
    email: `r${suffix}@x.com`,
    phone: `017${suffix}11`,
    password: 'secret1',
  });
  const b = await call('POST', '/auth/register', {
    name: 'Don',
    username: `don${suffix}`,
    email: `d${suffix}@x.com`,
    phone: `017${suffix}22`,
    password: 'secret1',
  });
  await call('POST', '/auth/verify', { channel: 'phone', code: a.otp.phone.dev_code }, a.token);
  ok('phone verification', true);

  await call(
    'PUT',
    '/donors/me',
    { blood_group: 'O+', district: 'Chattogram', area: 'GEC', latitude: 22.36, longitude: 91.82 },
    b.token
  );
  const s = await call(
    'GET',
    '/search/donors?bloodGroup=O%2B&district=Chattogram&lat=22.34&lng=91.83&maxKm=10&limit=5',
    null,
    a.token
  );
  ok('donor search with distance', s.total >= 1 && s.data[0].distance_km != null);

  const body = {
    patient_name: 'P',
    blood_group: 'O+',
    units: 1,
    hospital: 'CMCH',
    district: 'Chattogram',
    required_at: new Date(Date.now() + 7200e3).toISOString().slice(0, 19).replace('T', ' '),
    urgency: 'urgent',
    contact_phone: '01711111111',
  };
  const r1 = await call('POST', '/requests', body, a.token);
  ok('request created, verified badge', r1.verification === 'verified');
  const r2 = await call('POST', '/requests', body, a.token);
  ok('duplicate detected', r2.is_possible_duplicate === 1 && r2.duplicates.length > 0);

  await call('POST', `/requests/${r1.request_id}/accept`, null, b.token);
  const d = await call('GET', `/requests/${r1.request_id}`, null, a.token);
  ok('donor accepted -> DONOR_ACCEPTED', d.status === 'DONOR_ACCEPTED' && d.accepted_donors.length === 1);
  const n = await call('GET', '/notifications/unread-count', null, a.token);
  ok('requester notified', n.count >= 1);

  await call('POST', '/chat/send', { to: b.user.user_id, body: 'Can you donate?' }, a.token);
  const conv = await call('GET', '/chat/conversations', null, b.token);
  ok('chat conversation', conv.length === 1 && conv[0].unread === 1);

  await call('POST', `/requests/${r1.request_id}/status`, { status: 'DONOR_ON_WAY' }, a.token);
  const dd = await call('GET', '/donors/me', null, b.token);
  ok('reliability computed', dd.accepted_requests === 1);
  console.log('done');
})().catch((e) => {
  console.error('ERROR', e.message);
  process.exit(1);
});
