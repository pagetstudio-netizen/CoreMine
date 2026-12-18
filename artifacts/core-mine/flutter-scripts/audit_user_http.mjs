// Run only with an authorized dedicated account session in the private /tmp file.
// This script performs reads and bounded invalid-login probes, not financial writes.
import fs from 'node:fs/promises';
import { performance } from 'node:perf_hooks';

const session = JSON.parse(await fs.readFile(
  '/tmp/coremine-security-session.json', 'utf8'));
const report = [];
async function request(path, { role = 'user', body, method = 'GET' } = {}) {
  const start = performance.now();
  const response = await fetch(session.url + path, {
    method,
    headers: {
      apikey: session.anon,
      Authorization: `Bearer ${role === 'user' ? session.access : session.anon}`,
      'Content-Type': 'application/json',
    },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const data = await response.json().catch(() => null);
  return { status: response.status, data,
    milliseconds: Math.round(performance.now() - start) };
}

for (const table of ['user', 'recharge', 'retrait', 'bankcard',
  'produit_user', 'auto_user', 'gains_cm', 'bonus_user']) {
  for (const role of ['anonymous', 'user']) {
    const filter = role === 'user' ? `&id=neq.${session.userId}` : '';
    const result = await request(`/rest/v1/${table}?select=id&limit=1${filter}`,
      { role });
    report.push({ test: 'cross-account-read', table, role,
      status: result.status,
      leakedRows: Array.isArray(result.data) ? result.data.length : 0,
      deniedOrEmpty: result.status >= 400 ||
        (Array.isArray(result.data) && result.data.length === 0) });
  }
}

const own = await request(`/rest/v1/user?select=id,role&id=eq.${session.userId}`);
report.push({ test: 'own-profile', status: own.status,
  exactlyOwnProfile: Array.isArray(own.data) && own.data.length === 1 &&
    own.data[0].id === session.userId && own.data[0].role === 'user' });

const forbiddenCalls = [
  ['is_balance_admin_member', {}],
  ['is_balance_admin', {}],
  ['admin_dashboard_stats', {}],
  ['admin_list_users', { p_role: 'all', p_search: null }],
  ['admin_get_user_profile', { p_user_id: session.userId }],
  ['admin_search_recharges', { p_status: 'pending', p_search: null }],
  ['admin_search_withdrawals', { p_status: 'pending', p_search: null }],
  ['admin_list_user_products', { p_user_id: session.userId }],
  ['support_chat_admin_list_conversations', {}],
  ['support_chat_get_messages',
    { p_user_id: '00000000-0000-4000-8000-000000000001' }],
];
for (const [name, params] of forbiddenCalls) {
  const result = await request(`/rest/v1/rpc/${name}`,
    { body: params, method: 'POST' });
  report.push({ test: 'admin-authorization', rpc: name, status: result.status,
    denied: result.status >= 400 || result.data === false,
    code: result.data?.code });
}

// One invalid signature must never authenticate.
const forged = { ...session,
  access: session.access.slice(0, -12) + '000000000000' };
const signature = await fetch(session.url + '/auth/v1/user', {
  headers: { apikey: session.anon, Authorization: `Bearer ${forged.access}` },
});
report.push({ test: 'tampered-session-token', status: signature.status,
  denied: signature.status === 401 || signature.status === 403 });

// At most 5 failures on the supplied test account plus 1 random nonexistent ID.
// These are not a load test and cannot establish the absence of rate limiting.
const identity = JSON.parse(await fs.readFile(
  '/tmp/coremine-security-login-identity.json', 'utf8'));
for (let index = 0; index < 5; index++) {
  const result = await request('/auth/v1/token?grant_type=password', {
    role: 'anonymous', method: 'POST',
    body: { email: identity.email, password: `IncorrectAudit-${index}-not-real` },
  });
  report.push({ test: 'bounded-invalid-login', attempt: index + 1,
    status: result.status, code: result.data?.error_code,
    milliseconds: result.milliseconds });
  if (result.status === 429) break;
  await new Promise(resolve => setTimeout(resolve, 250));
}
const unknown = await request('/auth/v1/token?grant_type=password', {
  role: 'anonymous', method: 'POST',
  body: { email: `${crypto.randomUUID()}@example.invalid`,
    password: 'IncorrectAudit-not-real' },
});
report.push({ test: 'nonexistent-login-response', status: unknown.status,
  code: unknown.data?.error_code, milliseconds: unknown.milliseconds });

await fs.mkdir('/tmp/coremine-security', { recursive: true });
await fs.writeFile('/tmp/coremine-security/http-report.json',
  JSON.stringify(report, null, 2));
console.log(JSON.stringify(report, null, 2));
