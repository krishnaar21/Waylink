// Security: hostile data (a doctored backup restored on the phone) must stay plain text on every page and sheet,
// the page must refuse to run inside another site's frame, and the relay must refuse oversized or unsigned requests.
//   node web/tests/safe.mjs
import { createRequire } from 'node:module';
const { chromium } = createRequire(import.meta.url)('playwright');
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import { fileURLToPath } from 'node:url';
import { start as startRelay } from '../../relay/dev.mjs';
import { pair, LIMITS } from '../../relay/src/core.js';
import { linkPhone } from './phone.mjs';
import * as S from '../js/store.js';

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)));
const TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.mjs': 'text/javascript', '.css': 'text/css', '.svg': 'image/svg+xml', '.webp': 'image/webp', '.png': 'image/png', '.json': 'application/json' };
const PORT = 8767, RPORT = 8787;
const site = http.createServer((q, r) => {
  let p = decodeURIComponent(new URL(q.url, 'http://x').pathname);
  if (p === '/framed') { r.writeHead(200, { 'content-type': 'text/html' }); return r.end('<iframe src="/" width="900" height="600"></iframe>'); }
  if (p.endsWith('/')) p += 'index.html';
  const f = path.join(ROOT, p);
  if (!f.startsWith(ROOT) || !fs.existsSync(f)) { r.writeHead(404); return r.end(); }
  r.writeHead(200, { 'content-type': TYPES[path.extname(f)] || 'application/octet-stream' }); fs.createReadStream(f).pipe(r);
});
await new Promise((ok) => site.listen(PORT, ok));
const relay = await startRelay(RPORT, [`http://localhost:${PORT}`]);
const RELAY = `http://localhost:${RPORT}`;

let fails = 0;
const check = (ok, what) => { console.log(`${ok ? 'ok  ' : 'FAIL'} ${what}`); if (!ok) fails++; };

// ---------- The relay ----------
const m = new Map();
const store = { get: async (k) => m.get(k), put: async (k, v) => { m.set(k, v); }, delete: async (k) => { m.delete(k); }, deleteAll: async () => { m.clear(); } };
let pulled = 0;
const endless = new ReadableStream({ pull(c) { pulled += 1024; c.enqueue(new Uint8Array(1024)); } });
const big = await pair(new Request('http://x/', { method: 'POST', body: endless, duplex: 'half' }), store);
check(big.status === 413 && pulled <= LIMITS.hello + 8192, 'relay stops reading an endless upload with no length');
check((await fetch(`${RELAY}/v1/link/${'a'.repeat(32)}/vault`)).status === 401, 'relay refuses a link without its key');
check(!(await fetch(`${RELAY}/v1/pair/${'a'.repeat(22)}`, { headers: { origin: 'https://evil.example' } })).headers.get('access-control-allow-origin'), 'relay lets no other website read it');

// ---------- Hostile data on every page ----------
const EVIL = `x"'><img class="pwn" src="data:," onerror="window.__pwn=1"><b class="pwn">`;
const state = S.freshState(); S.seedSample(state); state.onboarded = true;
const plain = JSON.parse(JSON.stringify(state));
const real = plain.vehicles.find((v) => v.id === plain.active) || plain.vehicles[0];
const poison = (o) => { for (const k of Object.keys(o)) { if (typeof o[k] === 'string' || typeof o[k] === 'number') o[k] = EVIL; else if (o[k] && typeof o[k] === 'object') poison(o[k]); } };
// Words and ids everywhere, and one extra row of each kind where the numbers are hostile too.
const words = (o) => { for (const k of Object.keys(o)) { if (typeof o[k] === 'string' && !['model', 'country'].includes(k)) o[k] = EVIL + k; else if (o[k] && typeof o[k] === 'object' && k !== 'pts') words(o[k]); } };
for (const k of ['fuel', 'records', 'service', 'checklist', 'trips']) { const x = structuredClone(real[k][0] ?? { id: '', text: '' }); poison(x); real[k].push(x); }
const country = plain.profile.country;
words(plain); poison(real.tripA); plain.profile.country = country; real.photo = EVIL; plain.profile.photo = EVIL; real.id = plain.active = EVIL;

const browser = await chromium.launch();
const page = await (await browser.newContext({ viewport: { width: 1280, height: 900 } })).newPage();
const errors = [], blocked = [];
page.on('pageerror', (e) => errors.push(e.message));
page.on('console', (x) => { if (/Content Security Policy/i.test(x.text())) blocked.push(x.text()); });
await page.goto(`http://localhost:${PORT}/`);
await page.waitForFunction(() => window.__wlQr, null, { timeout: 10000 });
const phone = await linkPhone(await page.evaluate(() => window.__wlQr), RELAY, EVIL.slice(0, 55));
await phone.push(plain);
await page.waitForSelector('.wpage[data-page="overview"]', { timeout: 15000 });
const pwned = () => page.evaluate(() => (window.__pwn ? 'ran' : '') + [...document.querySelectorAll('.pwn')].map((x) => x.parentElement.className + ' ').join(''));
let opened = 0;
for (const k of ['overview', 'rides', 'service', 'fuel', 'garage', 'settings']) {
  await page.goto(`http://localhost:${PORT}/#${k}`); await page.waitForTimeout(120);
  const bad = await pwned(); check(!bad, `${k}: hostile text stays text ${bad}`);
  // Every sheet the page can open.
  const args = await page.evaluate(() => [...new Set([...document.querySelectorAll('[data-act="sheet"]')].map((x) => x.dataset.arg))]);
  for (const a of args) {
    await page.evaluate((q) => [...document.querySelectorAll('[data-act="sheet"]')].find((x) => x.dataset.arg === q)?.click(), a);
    await page.waitForTimeout(40); opened++;
    const b = await pwned(); if (b) check(false, `sheet ${a.slice(0, 40)}: ${b}`);
    await page.keyboard.press('Escape'); await page.waitForTimeout(20);
  }
}
check(opened > 15, `${opened} sheets opened with hostile data`);
for (const p of ['.tb-bike', '.tb-sync']) { if (await page.$(p)) { await page.click(p, { force: true }); await page.waitForTimeout(80); check(!(await pwned()), `${p} popover is safe`); await page.keyboard.press('Escape'); } }
check(!errors.length, 'no page errors ' + errors.slice(0, 3).join(' | '));
check(!blocked.length, 'nothing had to be stopped by the page policy ' + blocked.slice(0, 2).join(' | '));

// ---------- Framing ----------
const fr = await browser.newPage(); await fr.goto(`http://localhost:${PORT}/framed`); await fr.waitForTimeout(800);
const inner = fr.frames()[1];
check(!(await inner.evaluate(() => !!window.__wlQr || document.documentElement.style.display !== 'none').catch(() => false)), 'refuses to run inside another page');

await browser.close(); relay.close(); site.close();
process.exit(fails ? 1 : 0);
