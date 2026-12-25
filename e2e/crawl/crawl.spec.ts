import { appendFileSync, mkdirSync } from 'node:fs';
import { FAILED, labels, open, seen, tap, test } from '../compat/app';
import { student } from '../compat/seed';
import { planner } from '../profile/seed';

const PAGES = [
  'editor', 'timetables', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'professors', 'announcements', 'minors', 'faq',
  'bug-report', 'sample-timetables', 'course-guide', 'catalog', 'course', 'degree-audit', 'electives', 'compare', 'profile', 'guide', 'acad-drives',
];
const BUDGET = 200_000;
type B = { label: string; x: number; y: number; on: boolean };

/** Everything pressable and on screen, once per label. */
const buttons = (page: any): Promise<B[]> => page.evaluate(() => {
  const out = new Map();
  for (const e of document.querySelectorAll('flt-semantics-host [role=button], flt-semantics-host [flt-tappable], flt-semantics-host [role=tab], flt-semantics-host [role=checkbox], flt-semantics-host [role=switch], flt-semantics-host [role=radio]')) {
    const r = e.getBoundingClientRect();
    const x = r.x + r.width / 2, y = r.y + r.height / 2;
    const label = (e.getAttribute('aria-label') || e.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 80);
    if (r.width < 4 || r.height < 4 || x < 0 || y < 0 || x > innerWidth || y > innerHeight) continue;
    const key = label || `(no label ${Math.round(x)},${Math.round(y)})`;
    if (!out.has(key)) out.set(key, { label: key, x, y, on: e.getAttribute('aria-disabled') !== 'true' });
  }
  return [...out.values()];
});
const key = (l: string[]) => [...new Set(l)].sort().join('|');

for (const path of PAGES) {
  test(`crawl ${path}`, async ({ page, user, crashes }, info) => {
    const t0 = Date.now();
    mkdirSync('test-results/crawl-shots', { recursive: true });
    const note = (kind: string, trail: string, extra = '') =>
      appendFileSync('test-results/crawl.jsonl', JSON.stringify({ device: info.project.name, path, kind, trail, extra }) + '\n');
    let shots = 0;
    const shot = (trail: string) => page.screenshot({ path: `test-results/crawl-shots/${info.project.name}-${path}-${++shots}-${trail.replace(/[^\w]+/g, '_').slice(0, 60)}.png` });
    await student(user);
    await planner(user);
    const start = async () => {
      // A remembered sign-in would be checked with the real server.
      await page.goto('/robots.txt');
      await page.evaluate(() => {
        for (const k of Object.keys(localStorage)) if (k.startsWith('firebase:')) localStorage.removeItem(k);
        indexedDB.deleteDatabase('firebaseLocalStorageDb');
      });
      if (path === 'editor') { await open(page, '/timetables', user); await tap(page, /^Plan A/); await seen(page, /Save|Add course/i); }
      else await open(page, path === 'course' ? '/course/CS_F211' : `/${path}`, user);
      await page.waitForTimeout(1500);
      if ((await labels(page)).some((l) => /^Got it$/.test(l))) { await tap(page, /^Got it$/); await page.waitForTimeout(800); }
    };
    await start();
    let home = key(await labels(page));
    const first = await buttons(page);
    await shot('start');
    note('start', '', `${first.length} buttons`);

    const press = async (b: B, trail: string) => {
      const before = key(await labels(page));
      const pic = (await page.screenshot()).toString('base64');
      const url = page.url();
      const had = crashes.length;
      await page.mouse.click(b.x, b.y);
      await page.waitForTimeout(900);
      const after = await labels(page);
      if (crashes.length > had) { note('CRASH', trail, crashes.slice(had).join(' // ')); await shot('crash_' + trail); }
      const bad = after.filter((l) => FAILED.test(l) && !before.includes(l));
      if (bad.length) { note('error text', trail, bad.join(' / ').slice(0, 300)); await shot('error_' + trail); }
      if (!after.length) { note('BLANK', trail); await shot('blank_' + trail); }
      const same = key(after) === before && page.url() === url;
      if (same && b.on && (await page.screenshot()).toString('base64') === pic) note('nothing happened', trail);
      return { changed: !same, after };
    };

    for (const b of first) {
      if (Date.now() - t0 > BUDGET) { note('out of time', b.label); break; }
      if (key(await labels(page)) !== home || !page.url().includes(path === 'editor' ? '' : path)) { await start(); home = key(await labels(page)); }
      const { changed, after } = await press(b, b.label);
      if (!changed) continue;
      // What just opened: press what is new there too, then go Back.
      const known = new Set(first.map((f) => f.label));
      const fresh = (await buttons(page)).filter((x) => !known.has(x.label)).slice(0, 10);
      const here = key(after);
      for (const n of fresh) {
        if (Date.now() - t0 > BUDGET) break;
        await press(n, `${b.label} > ${n.label}`);
        if (key(await labels(page)) !== here) {
          await page.keyboard.press('Escape');
          await page.waitForTimeout(600);
          if (key(await labels(page)) !== here) break;
        }
      }
    }
    crashes.length = 0; // written down above
    note('end', '', `${Math.round((Date.now() - t0) / 1000)} s`);
  });
}
