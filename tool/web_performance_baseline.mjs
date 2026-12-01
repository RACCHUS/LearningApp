#!/usr/bin/env node
// ANA-006: repeatable web performance baseline for the LearningApp PWA.
//
// Drives headless Chrome over the DevTools protocol (no extra npm packages,
// Node >= 22 for the global WebSocket), loads the app, then clicks between
// the three primary destinations with real input events.
//
// Reports per run: FCP, LCP (usually absent: CanvasKit paints into a canvas,
// which LCP does not consider), CLS, long tasks / total blocking time, bytes
// on the wire (all origins, incl. Supabase), JS heap, and interaction latency
// (Event Timing, the data behind INP).
//
// Usage:
//   node tool/web_performance_baseline.mjs [--url URL] [--profile desktop|mobile]
//        [--runs N] [--chrome PATH] [--warm]
//
// Profiles: desktop = no throttling, 1350x940. mobile = 412x915 @2.625x,
// 4x CPU slowdown, 150 ms RTT / 1.6 Mbps down (Lighthouse "slow 4G").
// Run 1 is always cold (cache cleared); --warm adds warm-cache runs.
// Read-only against the site: it never signs in or writes data.

import { spawn } from 'node:child_process';
import { mkdtempSync, rmSync, existsSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { join } from 'node:path';

const args = Object.fromEntries(
  process.argv.slice(2).reduce((acc, a, i, all) => {
    if (a.startsWith('--')) {
      const next = all[i + 1];
      acc.push([a.slice(2), next && !next.startsWith('--') ? next : true]);
    }
    return acc;
  }, []),
);
const URL_ = args.url ?? 'https://learningapp-2ed8a.web.app/#/learn';
const PROFILE = args.profile ?? 'desktop';
const RUNS = Number(args.runs ?? 3);
const CHROME =
  args.chrome ??
  [
    'C:/Program Files/Google/Chrome/Application/chrome.exe',
    '/usr/bin/google-chrome',
    '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',
  ].find((p) => existsSync(p));
const PORT = 9300 + Math.floor(Math.random() * 500);
const sleep = (ms) => new Promise((r) => setTimeout(r, ms));

const OBSERVERS = `
  window.__perf = {lcp: null, cls: 0, long: [], ev: []};
  new PerformanceObserver(l => { const e = l.getEntries(); __perf.lcp = e[e.length - 1].startTime; })
    .observe({type: 'largest-contentful-paint', buffered: true});
  new PerformanceObserver(l => { for (const e of l.getEntries()) if (!e.hadRecentInput) __perf.cls += e.value; })
    .observe({type: 'layout-shift', buffered: true});
  new PerformanceObserver(l => { for (const e of l.getEntries()) __perf.long.push([e.startTime, e.duration]); })
    .observe({type: 'longtask', buffered: true});
  new PerformanceObserver(l => { for (const e of l.getEntries()) if (e.interactionId) __perf.ev.push([e.interactionId, e.duration]); })
    .observe({type: 'event', durationThreshold: 16, buffered: true});
`;

class Cdp {
  constructor(ws) {
    this.ws = ws;
    this.id = 0;
    this.pending = new Map();
    this.handlers = [];
    ws.onmessage = (m) => {
      const msg = JSON.parse(m.data);
      if (msg.id && this.pending.has(msg.id)) {
        const { resolve, reject } = this.pending.get(msg.id);
        this.pending.delete(msg.id);
        msg.error ? reject(new Error(msg.error.message)) : resolve(msg.result);
      } else if (msg.method) {
        for (const h of this.handlers) h(msg);
      }
    };
  }
  static async open(url) {
    const ws = new WebSocket(url);
    await new Promise((res, rej) => { ws.onopen = res; ws.onerror = rej; });
    return new Cdp(ws);
  }
  send(method, params = {}) {
    const id = ++this.id;
    this.ws.send(JSON.stringify({ id, method, params }));
    return new Promise((resolve, reject) => this.pending.set(id, { resolve, reject }));
  }
  on(h) { this.handlers.push(h); }
  async eval(expr) {
    const r = await this.send('Runtime.evaluate', { expression: expr, awaitPromise: true, returnByValue: true });
    return r.result.value;
  }
  close() { this.ws.close(); }
}

async function waitForEndpoint() {
  for (let i = 0; i < 100; i++) {
    try {
      const r = await fetch(`http://127.0.0.1:${PORT}/json/version`);
      if (r.ok) return;
    } catch {}
    await sleep(100);
  }
  throw new Error('Chrome did not open its debugging port');
}

async function newPage() {
  const r = await fetch(`http://127.0.0.1:${PORT}/json/new?about:blank`, { method: 'PUT' });
  const t = await r.json();
  return { cdp: await Cdp.open(t.webSocketDebuggerUrl), id: t.id };
}

async function clickByLabel(cdp, label) {
  // Rail/bar buttons read e.g. "Library" + newline + "Tab 2 of 3"; match the first line.
  const box = await cdp.eval(`(() => {
    const els = [...document.querySelectorAll('[role="button"], [aria-label]')]
      .filter(e => ((e.getAttribute('aria-label') || e.textContent || '').trim().split(String.fromCharCode(10))[0]) === ${JSON.stringify(label)});
    const e = els.sort((a, b) => a.getBoundingClientRect().width - b.getBoundingClientRect().width)[0];
    if (!e) return null;
    const r = e.getBoundingClientRect();
    return {x: r.x + r.width / 2, y: r.y + r.height / 2};
  })()`);
  if (!box) return false;
  for (const type of ['mousePressed', 'mouseReleased']) {
    await cdp.send('Input.dispatchMouseEvent', { type, x: box.x, y: box.y, button: 'left', clickCount: 1 });
  }
  return true;
}

async function measure(run, cold) {
  const { cdp, id } = await newPage();
  let wire = 0, requests = 0, supaWire = 0, supaReq = 0;
  const sizes = [];
  const starts = new Map();
  const timeline = [];
  const urls = new Map();
  cdp.on((m) => {
    if (m.method === 'Network.requestWillBeSent') {
      urls.set(m.params.requestId, m.params.request.url);
      starts.set(m.params.requestId, m.params.timestamp);
    }
    if (m.method === 'Network.loadingFinished') {
      requests++;
      wire += m.params.encodedDataLength;
      sizes.push([urls.get(m.params.requestId) || '?', m.params.encodedDataLength]);
      timeline.push([urls.get(m.params.requestId) || '?', starts.get(m.params.requestId), m.params.timestamp, m.params.encodedDataLength]);
      if ((urls.get(m.params.requestId) || '').includes('supabase.co')) {
        supaReq++;
        supaWire += m.params.encodedDataLength;
      }
    }
  });
  await cdp.send('Network.enable');
  await cdp.send('Page.enable');
  await cdp.send('Performance.enable');
  if (cold) {
    await cdp.send('Network.clearBrowserCache');
    await cdp.send('Network.clearBrowserCookies');
  }
  if (PROFILE === 'mobile') {
    await cdp.send('Emulation.setDeviceMetricsOverride', { width: 412, height: 915, deviceScaleFactor: 2.625, mobile: true });
    await cdp.send('Emulation.setCPUThrottlingRate', { rate: 4 });
    await cdp.send('Network.emulateNetworkConditions', {
      offline: false, latency: 150, downloadThroughput: (1.6 * 1024 * 1024) / 8, uploadThroughput: (750 * 1024) / 8,
    });
  } else {
    await cdp.send('Emulation.setDeviceMetricsOverride', { width: 1350, height: 940, deviceScaleFactor: 1, mobile: false });
  }
  await cdp.send('Page.addScriptToEvaluateOnNewDocument', { source: OBSERVERS });
  const t0 = Date.now();
  const nav = await cdp.send('Runtime.evaluate', { expression: 'performance.timeOrigin', returnByValue: true }).catch(() => null);
  let navMono = null;
  cdp.on((m) => { if (m.method === 'Network.requestWillBeSent' && navMono === null && m.params.type === 'Document') navMono = m.params.timestamp; });
  await cdp.send('Page.navigate', { url: URL_ });

  // Ready = first contentful paint plus 3 s with no new long task (cap 60 s).
  let fcp = null;
  for (let i = 0; i < 600 && fcp === null; i++) {
    await sleep(100);
    fcp = await cdp.eval(`(performance.getEntriesByName('first-contentful-paint')[0] || {}).startTime ?? null`).catch(() => null);
  }
  let quiet = 0, lastLong = -1;
  while (quiet < 30 && Date.now() - t0 < 60000) {
    await sleep(100);
    const n = await cdp.eval('__perf.long.length');
    quiet = n === lastLong ? quiet + 1 : 0;
    lastLong = n;
  }
  const load = await cdp.eval(`({lcp: __perf.lcp, cls: __perf.cls, long: __perf.long})`);
  const heapLoad = (await cdp.send('Performance.getMetrics')).metrics.find((m) => m.name === 'JSHeapUsedSize').value;
  const loadWire = wire, loadReq = requests;

  // Interactions: turn on Flutter semantics, then click Library, Progress,
  // Learn, Library, Progress (real input events), 2.5 s apart.
  await cdp.eval(`(() => { const p = document.querySelector('flt-semantics-placeholder'); if (p) p.click(); return !!p; })()`);
  await sleep(1500);
  if (args['debug-labels']) {
    console.error(await cdp.eval(`JSON.stringify({placeholder: !!document.querySelector('flt-semantics-placeholder'), labels: [...document.querySelectorAll('[aria-label], flt-semantics, [role]')].slice(0, 60).map(e => (e.getAttribute('aria-label') || e.getAttribute('role') || e.tagName) + '|' + (e.textContent || '').trim().slice(0, 30))})`));
  }
  const clicked = [];
  for (const label of ['Library', 'Progress', 'Learn', 'Library', 'Progress']) {
    clicked.push((await clickByLabel(cdp, label)) ? label : `${label}(missing)`);
    await sleep(2500);
  }
  const ev = await cdp.eval('__perf.ev');
  const perInteraction = Object.values(
    ev.reduce((a, [iid, d]) => ({ ...a, [iid]: Math.max(a[iid] || 0, d) }), {}),
  ).sort((a, b) => a - b);
  const heapEnd = (await cdp.send('Performance.getMetrics')).metrics.find((m) => m.name === 'JSHeapUsedSize').value;

  const tbt = load.long.filter(([s]) => fcp === null || s >= fcp).reduce((a, [, d]) => a + Math.max(0, d - 50), 0);
  cdp.close();
  await fetch(`http://127.0.0.1:${PORT}/json/close/${id}`).catch(() => {});
  const r = (v) => (v == null ? null : Math.round(v));
  return {
    run, cold, profile: PROFILE,
    fcp_ms: r(fcp), lcp_ms: r(load.lcp), cls: Number(load.cls.toFixed(4)),
    tbt_after_fcp_ms: r(tbt), long_tasks: load.long.length, longest_task_ms: r(Math.max(0, ...load.long.map(([, d]) => d))),
    load_requests: loadReq, load_wire_kb: r(loadWire / 1024),
    largest_kb: sizes.sort((a, b) => b[1] - a[1]).slice(0, args['full-urls'] ? 40 : 8)
      .map(([u, b]) => `${args['full-urls'] ? u.split('?')[0] : u.split('?')[0].split('/').slice(-2).join('/')} ${r(b / 1024)}`),
    supabase_requests: supaReq, supabase_wire_kb: r(supaWire / 1024),
    heap_after_load_mb: r(heapLoad / 1048576), heap_after_clicks_mb: r(heapEnd / 1048576),
    clicks: clicked, interaction_ms: perInteraction.map(r),
    ...(args.timeline ? { timeline: timeline.filter(([, s]) => s != null)
      .map(([u, s0, s1, b]) => ({ url: u.split('?')[0].replace(/^https:\/\/[^/]+/, ''), start_ms: r((s0 - navMono) * 1000), end_ms: r((s1 - navMono) * 1000), kb: r(b / 1024) }))
      .sort((a, b) => a.start_ms - b.start_ms) } : {}),
    interaction_worst_ms: r(perInteraction[perInteraction.length - 1]),
  };
}

const profileDir = mkdtempSync(join(tmpdir(), 'la-perf-'));
const chrome = spawn(CHROME, [
  '--headless=new', `--remote-debugging-port=${PORT}`, `--user-data-dir=${profileDir}`,
  '--no-first-run', '--no-default-browser-check', '--disable-extensions', 'about:blank',
], { stdio: 'ignore' });
try {
  await waitForEndpoint();
  const results = [];
  results.push(await measure(1, true));
  if (args.warm) for (let i = 2; i <= RUNS; i++) results.push(await measure(i, false));
  else for (let i = 2; i <= RUNS; i++) results.push(await measure(i, true));
  console.log(JSON.stringify({ url: URL_, profile: PROFILE, measured_at: new Date().toISOString(), results }, null, 2));
} finally {
  chrome.kill();
  await sleep(500);
  try { rmSync(profileDir, { recursive: true, force: true }); } catch {}
}
