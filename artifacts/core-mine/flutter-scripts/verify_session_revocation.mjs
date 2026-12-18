// Dedicated account credentials arrive only on stdin; sessions stay in memory.
// No financial changes. Only this newly created test session is signed out.
import fs from 'node:fs/promises';

const input = [];
for await (const chunk of process.stdin) input.push(chunk);
const credentials = JSON.parse(Buffer.concat(input).toString('utf8'));
const config = await fs.readFile(
  'core_mine/lib/backend/supabase/supabase.dart', 'utf8');
const url = config.match(/_kSupabaseUrl\s*=\s*'([^']+)'/)[1];
const anon = config.match(/_kSupabaseAnonKey\s*=\s*'([^']+)'/)[1];
const checks = [];
let session;
let signedOut = false;

async function request(path, { token = anon, method = 'GET', body } = {}) {
  const response = await fetch(url + path, {
    method,
    headers: {
      apikey: anon,
      Authorization: `Bearer ${token}`,
      'Content-Type': 'application/json',
    },
    ...(body ? { body: JSON.stringify(body) } : {}),
  });
  const data = await response.json().catch(() => null);
  return { status: response.status, data };
}

function check(name, passed, status) {
  checks.push({ name, passed, status });
}

try {
  const login = await request('/auth/v1/token?grant_type=password', {
    method: 'POST',
    body: {
      email: `${credentials.phone.replace(/\D/g, '')}@gmail.com`,
      password: credentials.password,
    },
  });
  delete credentials.password;
  if (login.status !== 200 || !login.data?.access_token) {
    throw new Error(`Test login failed (HTTP ${login.status})`);
  }
  session = login.data;
  const token = session.access_token;
  const ownPath = `/rest/v1/user?select=id,role&id=eq.${session.user.id}`;
  const own = await request(ownPath, { token });
  check('live-session-own-profile', own.status === 200 &&
    own.data?.length === 1 && own.data[0].id === session.user.id, own.status);
  const active = await request('/rest/v1/rpc/current_session_is_active',
    { token, method: 'POST', body: {} });
  check('live-session-check', active.status === 200 &&
    active.data === true, active.status);
  const foreign = await request(
    `/rest/v1/user?select=id&id=neq.${session.user.id}&limit=1`, { token });
  check('other-profiles-still-hidden',
    foreign.status === 200 && foreign.data?.length === 0, foreign.status);
  const admin = await request('/rest/v1/rpc/admin_dashboard_stats',
    { token, method: 'POST', body: {} });
  check('ordinary-user-admin-denied', admin.status === 403, admin.status);
  const missingReward = await request('/rest/v1/rpc/activate_cm_reward',
    { token, method: 'POST', body: { p_num: -1 } });
  check('live-session-reward-ownership-guard',
    missingReward.data?.code === 'P0002', missingReward.status);

  const logout = await request('/auth/v1/logout?scope=local',
    { token, method: 'POST' });
  signedOut = logout.status === 204;
  check('local-logout', signedOut, logout.status);
  for (const [name, path, options] of [
    ['revoked-profile-read', ownPath, {}],
    ['revoked-session-rpc', '/rest/v1/rpc/current_session_is_active',
      { method: 'POST', body: {} }],
    ['revoked-reward-rpc', '/rest/v1/rpc/activate_cm_reward',
      { method: 'POST', body: { p_num: -1 } }],
    ['revoked-admin-rpc', '/rest/v1/rpc/admin_dashboard_stats',
      { method: 'POST', body: {} }],
  ]) {
    const result = await request(path, { token, ...options });
    check(name, result.status === 401 &&
      result.data?.message === 'session_revoked', result.status);
  }
  const refresh = await request('/auth/v1/token?grant_type=refresh_token', {
    method: 'POST', body: { refresh_token: session.refresh_token },
  });
  check('revoked-refresh', refresh.status === 400, refresh.status);
  const publicCatalog = await request('/rest/v1/Produits?select=id&limit=1');
  check('anonymous-public-catalog-preserved',
    publicCatalog.status === 200, publicCatalog.status);
  const authUser = await request('/auth/v1/user', { token });
  console.log(JSON.stringify({
    checks,
    providerAuthUserAfterLogoutStatus: authUser.status,
    passed: checks.every(item => item.passed),
  }, null, 2));
  if (checks.some(item => !item.passed)) process.exitCode = 1;
} finally {
  if (session && !signedOut) {
    await request('/auth/v1/logout?scope=local',
      { token: session.access_token, method: 'POST' });
  }
  session = undefined;
}
