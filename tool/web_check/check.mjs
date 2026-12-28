// Opens the built site in Chrome and photographs its opening screen: the
// page starting the logo, the app carrying on, the first screen.
//   node tool/web_check/check.mjs <url> <output folder>
import { chromium } from 'playwright-core';
import { mkdirSync, writeFileSync } from 'node:fs';

const [url, out] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome' });
let failed = false;
for (const { name, look = 'none', width = 390, height = 844, slow = 1, reducedMotion = 'no-preference', visits = 1 } of [
  { name: 'normal' },
  { name: 'lent-en-cache', slow: 6, visits: 2 },
  { name: 'anim-reduites', reducedMotion: 'reduce' },
  { name: 'pc-pride', look: 'pride', width: 1200, height: 760 },
]) {
  const context = await browser.newContext({ viewport: { width, height }, reducedMotion });
  await context.addInitScript((look) => {
    localStorage.setItem('flutter.settings_ambiance', JSON.stringify(look));
    window.marks = {};
    const start = performance.now(), mark = (name, v) => { window.marks[name] ??= v ?? Math.round(performance.now() - start); };
    window.addEventListener('flutter-first-frame', () => mark('firstFrame'));
    let intro;
    Object.defineProperty(window, 'showtimeIntro', { configurable: true, get: () => intro, set: (v) => {
      intro = { takeOver: () => { const d = v.takeOver(); mark('takenAt'); mark('drawnByPage', +d.toFixed(2)); return d; } };
    } });
  }, look);
  const page = await context.newPage(), errors = [], frames = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  for (let v = 1; v < visits; v++) { await page.goto(url); await page.waitForTimeout(6000); }
  const cdp = await context.newCDPSession(page);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: slow });
  cdp.on('Page.screencastFrame', (e) => { frames.push([e.metadata.timestamp * 1000, e.data]); cdp.send('Page.screencastFrameAck', { sessionId: e.sessionId }).catch(() => {}); });
  await cdp.send('Page.startScreencast', { format: 'png', maxWidth: Math.round(width / 2), maxHeight: Math.round(height / 2) });
  await page.goto(url, { waitUntil: 'commit' });
  await page.waitForFunction(() => window.marks.firstFrame !== undefined, null, { timeout: 90000 });
  await page.waitForTimeout(slow > 1 ? 9000 : 5000);
  await cdp.send('Page.stopScreencast');
  const marks = await page.evaluate(() => window.marks);
  // A picture every 120 ms or so of what was really on screen.
  let kept = 0, lastAt = -1e9;
  for (const [at, data] of frames) if (at - lastAt >= 120 && kept < 26) {
    writeFileSync(`${out}/web-${name}-${String(kept++).padStart(2, '0')}-${String(Math.round(at - frames[0][0])).padStart(5, '0')}.png`, Buffer.from(data, 'base64')); lastAt = at;
  }
  console.log(`WEB ${name} ${JSON.stringify(marks)} frames=${frames.length} errors=${JSON.stringify(errors.slice(0, 5))}`);
  if (marks.firstFrame === undefined || marks.drawnByPage === undefined) failed = true;
  await context.close();
}
await browser.close();
process.exit(failed ? 1 : 0);
