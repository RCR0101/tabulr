import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import type { Page } from '@playwright/test';
import { type Button, buttons, go, labels, open, seen, tap, test } from '../compat/app';
import { student } from '../compat/seed';
import { record, SLOWER, wheel } from './record';
import { planner } from './seed';

/** One flame graph for every button, text field and scroll on every page: see README, "Profiler". */
const OUT = 'test-results/interactions';
const PAGES = [
  'editor', 'timetables', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'professors', 'announcements', 'minors', 'faq',
  'bug-report', 'sample-timetables', 'course-guide', 'catalog', 'course/CS_F211', 'degree-audit', 'electives', 'compare', 'profile', 'guide', 'acad-drives',
];
/** The sidebar is on every page; only one page measures it. */
const SHELL = /^(Search anything|Timetables$|Degree$|Week & Exams$|Past papers$|Courses & faculty$|Papers$|Help & support$|Appearance$|(Collapse|Expand) sidebar|Account)/;
const BUDGET = 150_000; // per page; what is left out is printed
/** Buttons that differ only by a day or a number, such as the grid's free hours, are pressed twice at most. */
const fewAlike = () => {
  const seen = new Map<string, number>();
  return ({ label }: Button) => {
    const shape = label.replace(/\b(Mon|Tues|Wednes|Thurs|Fri|Satur|Sun)day\b/g, '#').replace(/\d+/g, '#');
    seen.set(shape, (seen.get(shape) ?? 0) + 1);
    return seen.get(shape)! <= 2;
  };
};
const key = (l: string[]) => [...new Set(l)].sort().join('|');

test.describe.configure({ mode: 'parallel' });

for (const path of PAGES) {
  test(`interactions ${path}`, async ({ page, user, crashes }) => {
    const t0 = Date.now(), dir = `${OUT}/${path.replace(/\W/g, '-')}`;
    rmSync(dir, { recursive: true, force: true });
    mkdirSync(dir, { recursive: true });
    let n = 0;
    const measure = (what: string, work: () => Promise<unknown>) =>
      record(page, `${dir}/${String(++n).padStart(3, '0')} ${path.replace('/', ' ')}, ${what.replace(/[^\w &+.,()-]+/g, ' ').trim().slice(0, 70)}`, work, 700);
    const popups = (p: Page) => void p.close().catch(() => {});

    await student(user);
    await planner(user);
    const start = async () => {
      // A remembered sign-in would be checked with the real server.
      await page.goto('/robots.txt');
      await page.evaluate(() => {
        for (const k of Object.keys(localStorage)) if (k.startsWith('firebase:')) localStorage.removeItem(k);
        indexedDB.deleteDatabase('firebaseLocalStorageDb');
      });
      await open(page, path === 'editor' ? '/timetables' : `/${path}`, user);
      if (path === 'editor') { await tap(page, /^Plan A/); await seen(page, /Save|Add course/i); }
      await page.waitForTimeout(1500);
      if ((await labels(page)).some((l) => /^Got it$/.test(l))) { await tap(page, /^Got it$/); await page.waitForTimeout(800); }
      return key(await labels(page));
    };
    let home = await start();
    page.context().on('page', popups);
    const all = await buttons(page);
    const known = new Set(all.map((b) => b.label));

    /** Back to the page as it was: the cheap ways first, a fresh start last. */
    const restore = async () => {
      const there = async () => key(await labels(page)) === home;
      if (await there()) return;
      await page.keyboard.press('Escape');
      await page.waitForTimeout(400);
      if (await there()) return;
      if (path !== 'editor') { await go(page, path); await page.waitForTimeout(900); if (await there()) return; }
      home = await start();
    };
    const left: string[] = [];
    const press = (b: Button, trail: string) => measure(trail, () => page.mouse.click(b.x, b.y));

    await measure('scroll', () => wheel(page));
    home = await start();
    for (const b of all.filter((x) => x.on && (path === 'timetables' || !SHELL.test(x.label))).filter(fewAlike())) {
      if (Date.now() - t0 > BUDGET) { left.push(b.label); continue; }
      await restore();
      await press(b, b.label);
      // What it opened: its text fields and buttons too, one level down.
      if (key(await labels(page)) === home) continue;
      const here = key(await labels(page));
      for (const x of (await buttons(page)).filter((x) => x.on && !known.has(x.label)).slice(0, 8)) {
        if (Date.now() - t0 > BUDGET) { left.push(`${b.label} > ${x.label}`); continue; }
        known.add(x.label);
        await press(x, `${b.label} then ${x.label}`);
        if (key(await labels(page)) !== here) break;
      }
    }
    await restore();
    const fields = await page.locator('flt-semantics-host input, flt-semantics-host textarea').evaluateAll((l) => l.map((e) => {
      const r = e.getBoundingClientRect();
      return { x: r.x + r.width / 2, y: r.y + r.height / 2, label: e.getAttribute('aria-label') ?? 'text field' };
    }).filter((f) => f.y > 0 && f.y < innerHeight));
    for (const f of fields) {
      await restore();
      await page.mouse.click(f.x, f.y);
      await page.waitForTimeout(400);
      await measure(`type in ${f.label}`, () => page.keyboard.type('CS F2 sample', { delay: 90 }));
    }
    if (left.length) console.log(`${path}: out of time for ${left.length}: ${left.join(', ').slice(0, 400)}`);
    console.log(`${path}: ${n} interactions in ${Math.round((Date.now() - t0) / 1000)} s${crashes.length ? `, crashes: ${crashes.join(' / ')}` : ''}`);
    crashes.length = 0; // the crawler is what looks for bugs
    writeFileSync(`${dir}/how.txt`, `Every button, text field and scroll on each page, in a release build in Chrome with the processor slowed ${SLOWER} times, on made-up data. A freeze is a stretch where the page cannot answer; it is felt above about 50 ms.`);
  });
}
