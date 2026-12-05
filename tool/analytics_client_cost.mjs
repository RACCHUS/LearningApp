#!/usr/bin/env node
// ANA-402: what collecting analytics costs on a learner's device.
//
// Opens the same build as the same signed-in person many times, with the
// analytics switch off and on in turn, does the same clicks, and compares:
// start, main-thread work, time to respond to a click, requests, bytes sent and
// what is kept on the device. LOCAL Supabase only: it makes an account, opts it
// in, flips the local switch, and puts everything back.
//
//   flutter build web --release --output build/web-e2e --no-web-resources-cdn \
//     --dart-define=SITE_FEATURE_RPC_READY=true \
//     --dart-define=SUPABASE_URL=$API_URL --dart-define=SUPABASE_ANON_KEY=$ANON_KEY
//   node tool/analytics_client_cost.mjs --container supabase_db_LearningApp \
//     [--build build/web-e2e] [--pairs 10] [--profile desktop|phone] [--chrome PATH]
//
// Needs API_URL, ANON_KEY and SERVICE_ROLE_KEY in the environment, as
// `supabase status -o env` prints them. Exits 1 when a limit is passed.

import { spawn, execFileSync } from 'node:child_process';
import { randomUUID } from 'node:crypto';
import { existsSync, mkdtempSync, readFileSync, rmSync, statSync } from 'node:fs';
import { createServer } from 'node:http';
import { tmpdir } from 'node:os';
import { extname, join, normalize, resolve } from 'node:path';

const args = {};
for (let i = 2; i < process.argv.length; i += 2) args[process.argv[i].slice(2)] = process.argv[i + 1];
const BUILD = resolve(args.build ?? 'build/web-e2e');
const PAIRS = Number(args.pairs ?? 10);
const PROFILE = args.profile ?? 'desktop';
const CONTAINER = args.container;
const { API_URL, ANON_KEY, SERVICE_ROLE_KEY } = process.env;
const CHROME = args.chrome ?? [
  'C:/Program Files/Google/Chrome/Application/chrome.exe',
  '/usr/bin/google-chrome',
  '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
].find((p) => existsSync(p));

if (!/^http:\/\/(127\.0\.0\.1|localhost):\d+\/?$/.test(API_URL ?? '')) throw new Error('API_URL must be a local address');
if (!ANON_KEY || !SERVICE_ROLE_KEY) throw new Error('ANON_KEY and SERVICE_ROLE_KEY are needed');
if (!/^supabase_db_[\w-]+$/.test(CONTAINER ?? '')) throw new Error('--container supabase_db_... is needed');
if (!existsSync(join(BUILD, 'index.html'))) throw new Error(`No build in ${BUILD}`);

// How much more collecting may cost. One frame at 60 Hz is 16.7 ms. The phone's
// processor is slowed four times, and its times with it.
const SLOW = PROFILE === 'phone' ? 4 : 1;
const LIMITS = {
  start_ms: 100 * SLOW, main_thread_ms: 100 * SLOW, click_median_ms: 16 * SLOW, click_slowest_ms: 50 * SLOW,
  api_requests: 6, api_sent_kb: 15, kept_on_device_kb: 10,
};

const sleep = (ms) => new Promise((r) => setTimeout(r, ms));
const median = (v) => { const s = [...v].sort((a, b) => a - b); const m = s.length >> 1; return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2; };
const round = (v) => Math.round(v * 10) / 10;
const sql = (q) => execFileSync('docker', ['exec', CONTAINER, 'psql', '-U', 'postgres', '-v', 'ON_ERROR_STOP=1', '-qAtc', q], { encoding: 'utf8' }).trim();

async function api(path, { method = 'POST', token = SERVICE_ROLE_KEY, body } = {}) {
  const r = await fetch(API_URL.replace(/\/$/, '') + path, {
    method, body: body && JSON.stringify(body),
    headers: { apikey: token === SERVICE_ROLE_KEY ? SERVICE_ROLE_KEY : ANON_KEY, Authorization: `Bearer ${token}`, 'Content-Type': 'application/json' },
  });
  const text = await r.text();
  if (!r.ok) throw new Error(`${method} ${path}: ${r.status} ${text.slice(0, 200)}`);
  return text ? JSON.parse(text) : null;
}

const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.wasm': 'application/wasm', '.json': 'application/json', '.css': 'text/css', '.png': 'image/png', '.svg': 'image/svg+xml' };
function serve() {
  const server = createServer((req, res) => {
    const path = normalize(join(BUILD, decodeURIComponent(req.url.split('?')[0])));
    const file = path.startsWith(BUILD) && existsSync(path) && statSync(path).isFile() ? path : join(BUILD, 'index.html');
    res.writeHead(200, { 'Content-Type': TYPES[extname(file)] ?? 'application/octet-stream' });
    res.end(readFileSync(file));
  });
  return new Promise((r) => server.listen(0, '127.0.0.1', () => r(server)));
}

class Cdp {
  static async open(url) {
    const c = new Cdp();
    c.ws = new WebSocket(url); c.id = 0; c.waiting = new Map(); c.handlers = [];
    c.ws.onmessage = (m) => {
      const msg = JSON.parse(m.data);
      if (msg.id) { const w = c.waiting.get(msg.id); c.waiting.delete(msg.id); msg.error ? w.reject(new Error(msg.error.message)) : w.resolve(msg.result); }
      else for (const h of c.handlers) h(msg);
    };
    await new Promise((ok, bad) => { c.ws.onopen = ok; c.ws.onerror = bad; });
    return c;
  }
  send(method, params = {}) {
    const id = ++this.id;
    this.ws.send(JSON.stringify({ id, method, params }));
    return new Promise((ok, bad) => this.waiting.set(id, { resolve: ok, reject: bad }));
  }
  async eval(expression) {
    const r = await this.send('Runtime.evaluate', { expression, awaitPromise: true, returnByValue: true });
    return r.result.value;
  }
}

async function click(page, label) {
  const find = () => page.eval(`(() => {
    const e = [...document.querySelectorAll('[role="button"], [role="tab"], [aria-label]')]
      .filter(e => (e.getAttribute('aria-label') || e.textContent || '').trim().split('\\n')[0] === ${JSON.stringify(label)})
      .sort((a, b) => a.getBoundingClientRect().width - b.getBoundingClientRect().width)[0];
    if (!e) return null;
    const r = e.getBoundingClientRect();
    return { x: r.x + r.width / 2, y: r.y + r.height / 2 };
  })()`);
  // A slow phone takes a while to build the page's accessible elements.
  let at = await find();
  for (let i = 0; i < 100 && !at; i++) { await sleep(200); at = await find(); }
  if (!at) throw new Error(`"${label}" is not on the page`);
  for (const type of ['mousePressed', 'mouseReleased']) {
    await page.send('Input.dispatchMouseEvent', { type, ...at, button: 'left', clickCount: 1 });
  }
}

async function visit(browser, port, appUrl, session) {
  // A context of its own: nothing is left from the visit before.
  const { browserContextId } = await browser.send('Target.createBrowserContext');
  const { targetId } = await browser.send('Target.createTarget', { url: 'about:blank', browserContextId });
  const page = await Cdp.open(`ws://127.0.0.1:${port}/devtools/page/${targetId}`);
  const calls = [];
  page.handlers.push((m) => {
    if (m.method !== 'Network.requestWillBeSent') return;
    const { url, method, postData = '', headers } = m.params.request;
    if (url.startsWith(API_URL) && method !== 'OPTIONS') {
      calls.push({ name: url.split('?')[0].split('/').pop(), sent: url.length + postData.length + JSON.stringify(headers).length });
    }
  });
  for (const d of ['Network', 'Page', 'Performance']) await page.send(`${d}.enable`);
  const phone = PROFILE === 'phone';
  await page.send('Emulation.setDeviceMetricsOverride', phone
    ? { width: 412, height: 915, deviceScaleFactor: 2.625, mobile: true }
    : { width: 1350, height: 940, deviceScaleFactor: 1, mobile: false });
  if (phone) await page.send('Emulation.setCPUThrottlingRate', { rate: SLOW });
  await page.send('Page.addScriptToEvaluateOnNewDocument', { source: `
    localStorage.setItem('sb-127-auth-token', ${JSON.stringify(JSON.stringify(session))});
    window.__clicks = {};
    new PerformanceObserver(l => { for (const e of l.getEntries()) if (e.interactionId)
      __clicks[e.interactionId] = Math.max(__clicks[e.interactionId] || 0, e.duration); })
      .observe({ type: 'event', durationThreshold: 16, buffered: true });` });
  await page.send('Page.navigate', { url: appUrl });

  let start = null;
  for (let i = 0; i < 600 && start === null; i++) {
    await sleep(100);
    start = await page.eval(`performance.getEntriesByName('first-contentful-paint')[0]?.startTime ?? null`).catch(() => null);
  }
  await sleep(4000);
  await page.eval(`document.querySelector('flt-semantics-placeholder')?.click()`);
  await sleep(1500);
  for (let i = 0; i < 4; i++) {
    for (const label of ['Library', 'Progress', 'Learn']) { await click(page, label); await sleep(900); }
  }
  // What waits on the device is largest now; it is sent five seconds after the last event.
  const kept = await page.eval(`Object.entries(localStorage).filter(([k]) => k.includes('product_events')).reduce((n, [k, v]) => n + k.length + v.length, 0)`);
  await sleep(7000);
  const waiting = () => page.eval(`Object.keys(localStorage).filter(k => k.includes('product_events')).length`);
  let left = await waiting();
  for (let i = 0; i < 50 && left; i++) { await sleep(200); left = await waiting(); }
  const clicks = Object.values(await page.eval('__clicks'));
  const metrics = Object.fromEntries((await page.send('Performance.getMetrics')).metrics.map((m) => [m.name, m.value]));
  page.ws.close();
  await browser.send('Target.disposeBrowserContext', { browserContextId });
  return {
    start_ms: start, main_thread_ms: metrics.TaskDuration * 1000,
    // Clicks answered within 16 ms are not reported by the browser.
    click_median_ms: clicks.length ? median(clicks) : 16, click_slowest_ms: Math.max(16, ...clicks),
    api_requests: calls.length, api_sent_kb: calls.reduce((n, c) => n + c.sent, 0) / 1024,
    kept_on_device_kb: kept / 1024, events_left: left,
    analytics_calls: calls.filter((c) => /product_(events|analytics)/.test(c.name))
      .reduce((n, c) => ({ ...n, [c.name]: (n[c.name] ?? 0) + 1 }), {}),
  };
}

const before = sql(`SELECT enabled FROM private.site_feature_controls WHERE feature_key = 'analytics.product_events'`);
const setSwitch = (on) => sql(`UPDATE private.site_feature_controls SET enabled = ${on} WHERE feature_key = 'analytics.product_events'`);
const email = `analytics-cost-${randomUUID()}@example.test`;
const password = randomUUID();
let user, server, chrome;
const profileDir = mkdtempSync(join(tmpdir(), 'la-cost-'));
try {
  user = await api('/auth/v1/admin/users', { body: { email, password, email_confirm: true, app_metadata: { product_analytics_eligible: true } } });
  const signIn = () => api('/auth/v1/token?grant_type=password', { token: ANON_KEY, body: { email, password } });
  let session = await signIn();
  setSwitch(true);
  const status = await api('/rest/v1/rpc/get_my_product_analytics_privacy_status', { token: session.access_token, body: {} });
  await api('/rest/v1/rpc/set_product_analytics_consent', { token: session.access_token, body: { p_consent: true, p_policy_version: status.policy_version } });

  server = await serve();
  const appUrl = `http://127.0.0.1:${server.address().port}/#/learn`;
  const port = 9300 + Math.floor(Math.random() * 500);
  chrome = spawn(CHROME, ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profileDir}`, '--no-first-run', '--no-default-browser-check', '--disable-extensions', 'about:blank'], { stdio: 'ignore' });
  let version;
  for (let i = 0; i < 100 && !version; i++) { await sleep(100); version = await fetch(`http://127.0.0.1:${port}/json/version`).then((r) => r.json()).catch(() => null); }
  const browser = await Cdp.open(version.webSocketDebuggerUrl);

  const runs = { off: [], on: [] };
  const stored = () => Number(sql(`SELECT count(*) FROM analytics.product_events WHERE user_id = '${user.id}'`));
  await visit(browser, port, appUrl, session); // warms the server and the disk; not counted
  for (let i = 0; i < PAIRS; i++) {
    // off, on, then on, off: a machine that slows down does not favour either.
    for (const arm of i % 2 ? ['on', 'off'] : ['off', 'on']) {
      setSwitch(arm === 'on');
      session = await signIn();
      const was = stored();
      const result = await visit(browser, port, appUrl, session);
      result.events_stored = stored() - was;
      if (arm === 'on' ? result.events_stored < 10 || result.events_left : result.events_stored || Object.keys(result.analytics_calls).length) {
        throw new Error(`Not a fair comparison (${arm}): ${JSON.stringify(result)}`);
      }
      runs[arm].push(result);
      console.error(`pair ${i + 1} ${arm}`, JSON.stringify(result));
    }
  }

  let passed = true;
  console.log(`${PROFILE}, ${PAIRS} pairs, ${median(runs.on.map((r) => r.events_stored))} events in each visit with it on\n`);
  console.log('| Measure | Off | On | Difference in each pair: median (lowest to highest) | Limit |\n|---|---|---|---|---|');
  for (const [key, limit] of Object.entries(LIMITS)) {
    const diffs = runs.on.map((r, i) => r[key] - runs.off[i][key]);
    const ok = median(diffs) <= limit;
    passed &&= ok;
    console.log(`| ${key} | ${round(median(runs.off.map((r) => r[key])))} | ${round(median(runs.on.map((r) => r[key])))} | ${round(median(diffs))} (${round(Math.min(...diffs))} to ${round(Math.max(...diffs))}) | ${limit}${ok ? '' : ' **passed over**'} |`);
  }
  process.exitCode = passed ? 0 : 1;
} finally {
  setSwitch(before === 't');
  if (user) await api(`/auth/v1/admin/users/${user.id}`, { method: 'DELETE' }).catch((e) => console.error(e.message));
  server?.close();
  chrome?.kill();
  await sleep(500);
  try { rmSync(profileDir, { recursive: true, force: true }); } catch {}
}
