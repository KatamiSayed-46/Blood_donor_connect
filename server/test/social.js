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
(async () => {
  const { token } = await call('POST', '/auth/login', { identifier: 'donor1', password: 'password123' });
  const p = await call('POST', '/community/posts', { body: 'Donate blood, save lives' }, token);
  const r1 = await call('POST', `/community/posts/${p.post_id}/react`, { reaction: 'like' }, token);
  const r2 = await call('POST', `/community/posts/${p.post_id}/react`, { reaction: 'like' }, token);
  await call('POST', `/community/posts/${p.post_id}/comments`, { body: 'Great!' }, token);
  const list = await call('GET', '/community/posts', null, token);
  console.log(
    'like then toggle off:',
    r1.likes,
    r2.likes,
    '| comments:',
    list.data[0].comments,
    '| total posts',
    list.total
  );
})().catch((e) => {
  console.error('ERROR', e.message);
  process.exit(1);
});
