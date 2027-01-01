// node render.mjs [iphone|ipad|mac|iphone-duo|iphone-duo-open|creative ...]   Or one file, like ipad/08   Writes to ../images. Needs Google Chrome.
import { spawn } from 'node:child_process';
import { writeFileSync, readFileSync, rmSync, mkdirSync, mkdtempSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname } from 'node:path';
import { fileURLToPath } from 'node:url';
const root = dirname(fileURLToPath(import.meta.url)), only = process.argv.slice(2);
const window = {}; new Function('window', readFileSync(`${root}/config.js`, 'utf8'))(window);
const jobs = [];
const NAMES = ['every', 'save', 'mealie', 'cook', 'plan', 'shop', 'smart', 'follow', 'friend', 'closing'];
const add = (group, page, w, h, out) => { if (!only.length || only.some(o => o === group || out.startsWith(o))) jobs.push({ page, w, h, out }); };
NAMES.forEach((n, i) => add('iphone', `frame.html?frame=${i + 1}`, 1320, 2868, `iphone/${String(i + 1).padStart(2, '0')}-${n}.jpg`));
new Function('window', readFileSync(`${root}/devices.js`, 'utf8'))(window);
for (const [d, v] of Object.entries(window.DEVICES)) v.pages.forEach((p, i) => add(d, `set.html?device=${d}&frame=${i + 1}`, v.w, v.h, `${d}/${String(i + 1).padStart(2, '0')}-${p}.jpg`));
for (const [n, w, h] of [['header', 3840, 1646], ['search', 3840, 2560], ['universal', 5244, 2950]]) add('creative', 'creative.html', w, h, `creative/${n}.png`);

// Headless Chrome sometimes stops answering partway through, so a stalled frame gets a fresh browser.
const within = (promise, ms) => { let t; return Promise.race([promise, new Promise((_, no) => { t = setTimeout(() => no(new Error('stalled')), ms); })]).finally(() => clearTimeout(t)); };
const frames = 'new Promise(r => requestAnimationFrame(() => requestAnimationFrame(() => r("ok"))))';

async function browser() {
  const profile = mkdtempSync(`${tmpdir()}/app-store-chrome-`);
  const chrome = spawn('/Applications/Google Chrome.app/Contents/MacOS/Google Chrome', ['--headless=new', '--disable-gpu', '--hide-scrollbars', '--allow-file-access-from-files', '--force-color-profile=srgb', '--no-first-run', '--disable-features=MediaRouter', '--remote-debugging-port=0', `--user-data-dir=${profile}`, 'about:blank']);
  const close = async () => { const gone = new Promise(r => chrome.once('exit', r)); chrome.kill('SIGKILL'); await gone; rmSync(profile, { recursive: true, force: true, maxRetries: 5, retryDelay: 200 }); };
  try {
    const port = await within(new Promise(r => chrome.stderr.on('data', d => { const m = /ws:\/\/[^:]+:(\d+)/.exec(d); if (m) r(m[1]); })), 20000);
    const page = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page');
    const ws = new WebSocket(page.webSocketDebuggerUrl); await within(new Promise(r => ws.onopen = r), 10000);
    let id = 0, loaded; const wait = new Map();
    ws.onmessage = m => { const d = JSON.parse(m.data); if (d.id) wait.get(d.id)(d); else if (d.method === 'Page.loadEventFired') loaded?.(); };
    const send = (method, params = {}) => new Promise(r => { wait.set(++id, r); ws.send(JSON.stringify({ id, method, params })); });
    await within(send('Page.enable'), 10000);
    const shoot = async j => {
      await send('Emulation.setDeviceMetricsOverride', { width: j.w, height: j.h, deviceScaleFactor: 1, mobile: false });
      const done = new Promise(r => loaded = r);
      await send('Page.navigate', { url: `file://${root}/templates/${j.page}` }); await done;
      const ok = await send('Runtime.evaluate', { expression: `window.READY.then(() => ${frames})`, awaitPromise: true });
      if (ok.result.exceptionDetails) throw Object.assign(new Error(JSON.stringify(ok.result.exceptionDetails.exception)), { fatal: true });
      const shot = await send('Page.captureScreenshot', j.out.endsWith('.jpg') ? { format: 'jpeg', quality: 92 } : { format: 'png' });
      const out = `${root}/../images/${j.out}`; mkdirSync(dirname(out), { recursive: true }); writeFileSync(out, Buffer.from(shot.result.data, 'base64')); console.log(j.out);
    };
    return { shoot, close };
  } catch (e) { await close(); throw e; }
}

let current = await browser(), failed = false;
for (const j of jobs) {
  for (let attempt = 1; ; attempt++) {
    try { await within(current.shoot(j), 15000); break; } catch (e) {
      if (e.fatal || attempt === 4) { console.error('FAILED', j.out, e.message); failed = true; break; }
      await current.close(); current = await browser();
    }
  }
}
await current.close(); process.exit(failed ? 1 : 0);
