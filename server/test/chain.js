// Run API with CHAIN_WAIT_MS=3000 : node test/chain.js
const base = process.env.API || 'http://localhost:4000/api';
const call = async (m, p, b, t) => {
  const r = await fetch(base + p, {
    method: m,
    headers: { 'Content-Type': 'application/json', ...(t && { Authorization: 'Bearer ' + t }) },
    body: b && JSON.stringify(b),
  });
  const j = await r.json();
  if (!r.ok) throw new Error(p + ' ' + JSON.stringify(j));
  return j;
};
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
(async () => {
  const sfx = Date.now().toString().slice(-6);
  const req = await call('POST', '/auth/register', {
    name: 'Chain Req',
    username: `chain${sfx}`,
    email: `c${sfx}@x.com`,
    phone: `016${sfx}11`,
    password: 'secret1',
  });
  const body = {
    patient_name: 'P',
    blood_group: 'O+',
    units: 1,
    hospital: 'CMCH',
    district: 'Chattogram',
    latitude: 22.3569,
    longitude: 91.8318,
    required_at: new Date(Date.now() + 1800e3).toISOString().slice(0, 19).replace('T', ' '),
    urgency: 'critical',
  };
  const r = await call('POST', '/requests', body, req.token);
  const rank = await call('GET', `/matching/request/${r.request_id}`, null, req.token);
  console.log('ranked donors:', rank.donors.map((d) => `${d.name} ${d.score}% ${d.eta_minutes}min`).join(' | '));
  await sleep(1500);
  let c = await call('GET', `/chain/${r.request_id}`, null, req.token);
  console.log('after start:', JSON.stringify(c.groups.map((g) => [g.group, g.notified, g.pending])));
  const d1 = await call('POST', '/auth/login', { identifier: 'donor1', password: 'password123' });
  await call('POST', `/requests/${r.request_id}/accept`, null, d1.token);
  await sleep(4000);
  c = await call('GET', `/chain/${r.request_id}`, null, req.token);
  console.log(
    'after accept:',
    JSON.stringify(c.groups.map((g) => [g.group, g.notified, g.accepted, g.pending, g.skipped])),
    'running:',
    c.running
  );
})().catch((e) => {
  console.error('ERROR', e.message);
  process.exit(1);
});
