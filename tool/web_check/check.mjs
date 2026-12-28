// Opens the built site in Chrome and photographs its opening screen: the
// page's own logo, the app taking over, the first screen.
//   node tool/web_check/check.mjs <url> <output folder>
import { chromium } from 'playwright-core';
import { mkdirSync } from 'node:fs';

const [url, out] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const browser = await chromium.launch({ channel: 'chrome' });
let failed = false;
for (const [look, width, height] of [['none', 390, 844], ['halloween', 390, 844], ['pride', 1200, 760]]) {
  const context = await browser.newContext({ viewport: { width, height } });
  await context.addInitScript((look) => {
    localStorage.setItem('flutter.settings_ambiance', JSON.stringify(look));
    window.marks = {};
    const start = performance.now(), mark = (name) => { window.marks[name] ??= Math.round(performance.now() - start); };
    window.addEventListener('flutter-first-frame', () => mark('firstFrame'));
    const watch = () => {
      const intro = document.getElementById('intro');
      if (intro) mark('introShown');
      if (!intro && window.marks.introShown !== undefined) return mark('introGone');
      requestAnimationFrame(watch);
    };
    requestAnimationFrame(watch);
  }, look);
  const page = await context.newPage(), errors = [];
  page.on('pageerror', (e) => errors.push(String(e)));
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
  const shot = (n) => page.screenshot({ path: `${out}/web-${look}-${n}.png` });
  await page.goto(url, { waitUntil: 'commit' });
  await page.waitForSelector('#intro svg');
  await page.waitForTimeout(450);
  await shot('1-page');
  await page.waitForFunction(() => window.marks.introGone !== undefined, null, { timeout: 60000 });
  for (const n of ['2-relais', '3-ouverture', '4-ouverture', '5-ouverture']) await shot(n);
  await page.waitForTimeout(3500);
  await shot('6-ecran');
  const marks = await page.evaluate(() => window.marks);
  const sound = await page.evaluate(async () => (await fetch('assets/assets/sounds/check.wav')).status);
  console.log(`WEB ${look} ${width}px ${JSON.stringify(marks)} sound=${sound} errors=${JSON.stringify(errors.slice(0, 5))}`);
  if (marks.firstFrame === undefined || sound !== 200) failed = true;
  await context.close();
}
await browser.close();
process.exit(failed ? 1 : 0);
