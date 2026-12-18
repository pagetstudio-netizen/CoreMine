// Authorized read-only browser journey. Password is read only from process stdin.
// Chromium must already be listening on local debugging port 9223.
import fs from 'node:fs/promises';

const password = (await new Promise(resolve => {
  let value = '';
  process.stdin.setEncoding('utf8');
  process.stdin.on('data', chunk => value += chunk);
  process.stdin.on('end', () => resolve(value));
})).trim();
const identity = JSON.parse(await fs.readFile(
  '/tmp/coremine-security-login-identity.json', 'utf8'));
const base = `https://${process.env.REPLIT_DEV_DOMAIN}`;
const targets = await (await fetch('http://127.0.0.1:9223/json')).json();
const target = targets.find(x => x.type === 'page');
const socket = new WebSocket(target.webSocketDebuggerUrl);
await new Promise(resolve => socket.addEventListener('open', resolve, { once: true }));
let nextId = 0;
const callbacks = new Map();
const errors = [];
socket.addEventListener('message', ({ data }) => {
  const message = JSON.parse(data);
  if (message.id) {
    const callback = callbacks.get(message.id);
    callbacks.delete(message.id);
    if (message.error) callback?.reject(new Error(message.error.message));
    else callback?.resolve(message.result);
  }
  if (message.method === 'Runtime.exceptionThrown') {
    errors.push(message.params.exceptionDetails.text);
  }
});
function cdp(method, params = {}) {
  return new Promise((resolve, reject) => {
    const id = ++nextId;
    callbacks.set(id, { resolve, reject });
    socket.send(JSON.stringify({ id, method, params }));
  });
}
const delay = ms => new Promise(resolve => setTimeout(resolve, ms));
async function evaluate(expression) {
  const result = await cdp('Runtime.evaluate',
    { expression, returnByValue: true, awaitPromise: true });
  if (result.exceptionDetails) throw new Error(result.exceptionDetails.text);
  return result.result?.value;
}
async function click(x, y) {
  await cdp('Input.dispatchMouseEvent', { type: 'mousePressed', x, y,
    button: 'left', clickCount: 1 });
  await cdp('Input.dispatchMouseEvent', { type: 'mouseReleased', x, y,
    button: 'left', clickCount: 1 });
}
async function snapshot(name) {
  await evaluate("document.querySelector('flt-semantics-placeholder')?.click()");
  await delay(400);
  const image = await cdp('Page.captureScreenshot', { format: 'jpeg', quality: 75 });
  await fs.writeFile(`/tmp/coremine-security/${name}.jpg`,
    Buffer.from(image.data, 'base64'));
  const state = await evaluate(`JSON.stringify({
    route:location.pathname,
    text:document.body.innerText.slice(0,12000),
    inputs:[...document.querySelectorAll('input')].map(e=>({
      type:e.type, label:e.getAttribute('aria-label'),
      placeholder:e.getAttribute('placeholder'),
      bounds:JSON.stringify(e.getBoundingClientRect().toJSON())
    }))
  })`);
  const parsed = JSON.parse(state);
  // Do not log profile/account details; keep screenshot evidence private in /tmp.
  return { route: parsed.route, textLength: parsed.text.length,
    adminVisible: parsed.text.includes('Panel administrateur'),
    errorVisible: /Error|Exception|erreur inattendue/i.test(parsed.text),
    inputs: parsed.inputs };
}
await cdp('Page.enable');
await cdp('Runtime.enable');
await cdp('Emulation.setDeviceMetricsOverride',
  { width: 402, height: 874, deviceScaleFactor: 1, mobile: true });
await cdp('Page.navigate', { url: base + '/login' });
await delay(6500);
await evaluate("document.querySelector('flt-semantics-placeholder')?.click()");
await delay(700);
await click(180, 235);
await cdp('Input.insertText', { text: identity.phone });
await click(180, 330);
await cdp('Input.insertText', { text: password });
await click(190, 438);
await delay(5000);
const login = await snapshot('browser-after-login');
const report = [{ step: 'normal-login', ...login }];
console.log(JSON.stringify(report[0]));
if (login.route !== '/login' && login.route !== '/') {
  for (const route of ['/home', '/p2p', '/miner', '/communaute',
    '/actifs', '/recharge', '/retrait', '/historique', '/admin/balances']) {
    await cdp('Page.navigate', { url: base + route });
    await delay(2200);
    const state = await snapshot('browser-' + route.replaceAll('/', '-'));
    report.push({ step: route, ...state });
    console.log(JSON.stringify(report.at(-1)));
  }
}
await fs.writeFile('/tmp/coremine-security/browser-report.json',
  JSON.stringify({ report, runtimeErrors: errors }, null, 2));
socket.close();
