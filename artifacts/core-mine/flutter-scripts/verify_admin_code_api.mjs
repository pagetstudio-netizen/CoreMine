// Authorized ordinary-account check. Reads credentials from stdin only.
// Never enrolls a code or changes any user's privileges.
import fs from 'node:fs/promises';
const chunks = [];
for await (const chunk of process.stdin) chunks.push(chunk);
const credentials = JSON.parse(Buffer.concat(chunks).toString('utf8'));
const source = await fs.readFile(
  'core_mine/lib/backend/supabase/supabase.dart', 'utf8');
const url = source.match(/_kSupabaseUrl\s*=\s*'([^']+)'/)[1];
const anon = source.match(/_kSupabaseAnonKey\s*=\s*'([^']+)'/)[1];
let token;
const checks = [];
async function request(path, body, bearer = token || anon) {
  const response = await fetch(url + path, {
    method: body === undefined ? 'GET' : 'POST',
    headers: { apikey: anon, Authorization: `Bearer ${bearer}`,
      'Content-Type': 'application/json' },
    ...(body === undefined ? {} : { body: JSON.stringify(body) }),
  });
  return { status: response.status,
    data: await response.json().catch(() => null) };
}
try {
  const login = await request('/auth/v1/token?grant_type=password', {
    email: `${credentials.phone.replace(/\D/g, '')}@gmail.com`,
    password: credentials.password,
  });
  delete credentials.password;
  if (login.status !== 200) throw new Error(`Login failed: ${login.status}`);
  token = login.data.access_token;
  const membership = await request('/rest/v1/rpc/is_balance_admin_member', {});
  if (membership.data !== false) throw new Error('Ordinary test account required');
  for (const [name, body] of [
    ['admin_verify_access_code', { p_code: '000001' }],
    ['admin_enroll_access_code', { p_code: '000001' }],
    ['admin_change_access_code',
      { p_current_code: '000001', p_new_code: '000002' }],
  ]) {
    const result = await request(`/rest/v1/rpc/${name}`, body);
    checks.push({ name, role: 'ordinary', status: result.status,
      passed: result.status === 403 && result.data?.message === 'admin_only' });
    const anonymous = await request(`/rest/v1/rpc/${name}`, body, anon);
    checks.push({ name, role: 'anonymous', status: anonymous.status,
      passed: anonymous.status === 401 });
  }
  const missing = await request('/rest/v1/userr?select=id&limit=1');
  const hintsStillExposed = Boolean(missing.data?.hint);
  console.log(JSON.stringify({
    checks, passed: checks.every(check => check.passed),
    schemaHintStillExposed: hintsStillExposed,
  }, null, 2));
  if (checks.some(check => !check.passed)) process.exitCode = 1;
} finally {
  if (token) await request('/auth/v1/logout?scope=local', {});
}
