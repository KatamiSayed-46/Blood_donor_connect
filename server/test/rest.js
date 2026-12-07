const base = process.env.API || 'http://localhost:4000/api';
const call = async (m, p, b, t, raw) => {
  const r = await fetch(base + p, {
    method: m,
    headers: { 'Content-Type': 'application/json', ...(t && { Authorization: 'Bearer ' + t }) },
    body: b && JSON.stringify(b),
  });
  if (raw) return r;
  const j = await r.json();
  if (!r.ok) throw new Error(p + ' ' + JSON.stringify(j));
  return j;
};
(async () => {
  const a = await call('POST', '/auth/login', { identifier: 'admin', password: 'admin123' });
  const d = await call('POST', '/auth/login', { identifier: 'donor1', password: 'password123' });
  console.log('stats', JSON.stringify(await call('GET', '/admin/stats', null, a.token)));
  const pdf = await call('GET', '/reports/requests-by-blood-group/pdf?token=' + a.token, null, null, true);
  console.log('pdf', pdf.status, pdf.headers.get('content-type'), (await pdf.arrayBuffer()).byteLength, 'bytes');
  console.log('report json', JSON.stringify((await call('GET', '/reports/donors', null, a.token)).rows.length), 'rows');
  console.log('non-admin blocked:', (await call('GET', '/admin/stats', null, d.token, true)).status);
  console.log(
    'ai',
    (await call('POST', '/ai/chat', { message: 'Where can I find an O+ donor?' }, d.token)).reply.slice(0, 60)
  );
  const img =
    'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==';
  const up = await call('POST', '/uploads', { data: img }, d.token);
  console.log('upload', up.storage, up.url, (await fetch(up.url)).status);
  const reqs = await call('GET', '/requests?limit=1', null, d.token);
  const sq = await call(
    'POST',
    '/squads',
    { request_id: reqs.data[0].request_id },
    (
      await call('POST', '/auth/login', {
        identifier: String(reqs.data[0].requester_username),
        password: 'secret1',
      }).catch(() => ({}))
    ).token || d.token
  ).catch((e) => ({ error: e.message.slice(0, 60) }));
  console.log('squad', JSON.stringify(sq).slice(0, 80));
})().catch((e) => {
  console.error('ERROR', e.message);
  process.exit(1);
});
