// Continues the authorized read-only browser session; never submits a payment.
import fs from 'node:fs/promises';

const base = `https://${process.env.REPLIT_DEV_DOMAIN}`;
const target = (await (await fetch('http://127.0.0.1:9223/json')).json())
  .find(x => x.type === 'page');
const socket = new WebSocket(target.webSocketDebuggerUrl);
await new Promise(resolve => socket.addEventListener('open', resolve, { once: true }));
let id = 0;
const pending = new Map();
socket.addEventListener('message', ({ data }) => {
  const message = JSON.parse(data);
  const item = pending.get(message.id);
  if (!item) return;
  pending.delete(message.id);
  if (message.error) item.reject(new Error(message.error.message));
  else item.resolve(message.result);
});
function cdp(method, params = {}) {
  return new Promise((resolve, reject) => {
    pending.set(++id, { resolve, reject });
    socket.send(JSON.stringify({ id, method, params }));
  });
}
const wait = ms => new Promise(resolve => setTimeout(resolve, ms));
async function js(expression) {
  const result = await cdp('Runtime.evaluate',
    { expression, returnByValue: true, awaitPromise: true });
  if (result.exceptionDetails) throw new Error(result.exceptionDetails.text);
  return result.result?.value;
}
async function click(x, y) {
  await cdp('Input.dispatchMouseEvent',
    { type: 'mousePressed', button: 'left', clickCount: 1, x, y });
  await cdp('Input.dispatchMouseEvent',
    { type: 'mouseReleased', button: 'left', clickCount: 1, x, y });
}
async function navigate(path) {
  await cdp('Page.navigate', { url: base + path });
  await wait(2000);
  await js("document.querySelector('flt-semantics-placeholder')?.click()");
  await wait(300);
}
async function clickText(label) {
  const bounds = await js(`(() => {
    const elements = [...document.querySelectorAll('flt-semantics,button')];
    const node = elements.reverse().find(e =>
      e.getAttribute('aria-label') === ${JSON.stringify(label)} ||
      e.textContent.trim() === ${JSON.stringify(label)});
    if (!node) return null;
    const b = node.getBoundingClientRect();
    return {x:b.x+b.width/2,y:b.y+b.height/2};
  })()`);
  if (!bounds) return false;
  await click(bounds.x, bounds.y);
  await wait(800);
  return true;
}
async function capture(name) {
  const shot = await cdp('Page.captureScreenshot',
    { format: 'jpeg', quality: 75 });
  await fs.writeFile(`/tmp/coremine-security/${name}.jpg`,
    Buffer.from(shot.data, 'base64'));
}
const report = [];
await cdp('Page.enable');
await cdp('Runtime.enable');
await navigate('/home');
// Exercise the actual navbar instead of only direct route loading.
for (const [label, x] of [['P2P', 120], ['Miner', 201],
  ['Community', 282], ['Assets', 362], ['Welcome', 40]]) {
  await click(x, 832);
  await wait(1000);
  report.push({ test: 'navbar-tap', label, route: await js('location.pathname') });
}
await navigate('/home');
await click(364, 764);
await wait(800);
report.push({ test: 'support-open',
  opened: await js("document.body.innerText.includes('Service client')") });
await capture('browser-support-open');
report.push({ test: 'support-close', closeFound: await clickText('Fermer') });

await navigate('/recharge');
let mtnFound = await clickText('MTN Mobile Money');
if (!mtnFound) await click(180, 570);
await wait(600);
report.push({ test: 'missing-deposit-number',
  route: await js('location.pathname'),
  blocked: await js("location.pathname === '/recharge'"),
  messageVisible: await js("document.body.innerText.includes('numéro de dépôt valide')") });
await capture('browser-recharge-number-validation');
const identity = JSON.parse(await fs.readFile(
  '/tmp/coremine-security-login-identity.json', 'utf8'));
await js("document.querySelector('input[type=tel]')?.focus()");
await cdp('Input.insertText', { text: identity.phone });
await js('document.activeElement?.blur()');
await wait(300);
for (const [label, expected] of [
  ['MTN Mobile Money', '/mtn'], ['Orange Money', '/orange']]) {
  const found = await clickText(label);
  await wait(1500);
  report.push({ test: 'deposit-instructions', label, found,
    correctRoute: await js(`location.pathname === ${JSON.stringify(expected)}`) });
  await capture('browser-deposit-' + expected.slice(1));
  // Never click Terminé: this would declare a real pending deposit.
  if (await js(`location.pathname === ${JSON.stringify(expected)}`)) {
    await js('history.back()');
    await wait(900);
  }
}
for (const route of ['/mtn', '/orange']) {
  await navigate(route);
  report.push({ test: 'missing-number-direct-route', route,
    returnedToRecharge: await js("location.pathname === '/recharge'") });
}
await fs.writeFile('/tmp/coremine-security/interactions-report.json',
  JSON.stringify(report, null, 2));
console.log(JSON.stringify(report, null, 2));
socket.close();
