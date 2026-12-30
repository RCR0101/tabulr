import { appendFileSync, mkdirSync } from 'node:fs';
import { asAdmin, type Button, buttons, expect, FAILED, labels, open, seen, tap, test } from '../compat/app';
import { put, student } from '../compat/seed';
import { planner } from '../profile/seed';

const PAGES = [
  'editor', 'timetables', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'professors', 'announcements', 'minors', 'faq',
  'bug-report', 'sample-timetables', 'course-guide', 'catalog', 'course', 'degree-audit', 'electives', 'compare', 'profile', 'guide', 'acad-drives',
  'registration', 'semester-plan', 'status', 'credits', 'admin',
];
const BUDGET = Number(process.env.BUDGET ?? 200_000);
const SHARED = /^(Search( anything.*)?|Timetables|Degree|Week & Exams|Past papers|Courses & faculty|Papers|Help & support|Appearance|(Collapse|Expand) sidebar|More|Menu|Open navigation menu)$/;
const key = (l: string[]) => [...new Set(l)].sort().join('|');

for (const path of PAGES) {
  test(`crawl ${path}`, async ({ page, user, crashes }, info) => {
    mkdirSync('test-results/crawl-shots', { recursive: true });
    const note = (kind: string, trail: string, extra = '') =>
      appendFileSync('test-results/crawl.jsonl', JSON.stringify({ device: info.project.name, path, kind, trail, extra }) + '\n');
    let shots = 0;
    const shot = (trail: string) => page.screenshot({ path: `test-results/crawl-shots/${info.project.name}-${path}-${++shots}-${trail.replace(/[^\w]+/g, '_').slice(0, 60)}.png` });
    await student(user);
    await planner(user);
    if (path === 'admin') {
      await put(`admin_emails/${user}@hyderabad.bits-pilani.ac.in`, { role: 'admin' });
      await asAdmin(page);
    }
    const broken: string[] = [];
    const start = async () => {
      // A remembered sign-in would be checked with the real server.
      await page.goto('/robots.txt');
      await page.evaluate(() => {
        sessionStorage.clear(); // a debug build keeps the emulator's address here, and trips over it
        for (const k of Object.keys(localStorage)) if (k.startsWith('firebase:')) localStorage.removeItem(k);
        return new Promise<void>((done) => {
          const gone = indexedDB.deleteDatabase('firebaseLocalStorageDb');
          gone.onsuccess = gone.onerror = () => done();
        });
      });
      if (path === 'editor' || path === 'registration' || path === 'course') {
        // Room to reach it first; then back to the size being tried.
        const size = page.viewportSize()!;
        await page.setViewportSize({ width: size.width, height: Math.max(size.height, 640) });
        if (path === 'course') { // no address of its own
          await open(page, '/catalog', user);
          await tap(page, /^BIO F205/);
          await seen(page, /^In charge/);
        } else {
          await open(page, '/timetables', user);
          await tap(page, /^Plan A/);
          await seen(page, /^(Register|Registration)$|^My Plan/);
        }
        if (path === 'registration') { await tap(page, /^(Register|Registration)$/); await seen(page, /^Remaining \(/); }
        await page.setViewportSize(size);
      }
      else await open(page, `/${path}`, user);
      await page.waitForTimeout(1500);
      if ((await labels(page)).some((l) => /^Got it$/.test(l))) { await tap(page, /^Got it$/); await page.waitForTimeout(800); }
    };
    await start();
    const t0 = Date.now();
    let home = key(await labels(page));
    // The sidebar is the same everywhere, and ate the time meant for each page's own buttons.
    // Nor is every free hour of the week worth a press: three of a kind will do.
    const kinds = new Map<string, number>();
    const first = (await buttons(page)).filter((b) => {
      const kind = b.label.replace(/\d+|\b(Mon|Tues?|Wed(nes)?|Thu(rs)?|Fri|Satu?r?|Sun)(day)?\b/g, '#');
      kinds.set(kind, (kinds.get(kind) ?? 0) + 1);
      return (path === 'timetables' || !SHARED.test(b.label)) && kinds.get(kind)! <= 3;
    });
    await shot('start');
    note('start', '', `${first.length} buttons`);

    const press = async (b: Button, trail: string) => {
      const before = key(await labels(page));
      const pic = (await page.screenshot()).toString('base64');
      const url = page.url();
      const had = crashes.length;
      await page.mouse.click(b.x, b.y);
      await page.waitForTimeout(900);
      let after = await labels(page);
      if (!after.length) { await page.waitForTimeout(2000); after = await labels(page); } // between two pages
      if (crashes.length > had) { note('CRASH', trail, crashes.slice(had).join(' // ')); await shot('crash_' + trail); }
      const bad = after.filter((l) => FAILED.test(l) && !before.includes(l));
      if (bad.length) { note('error text', trail, bad.join(' / ').slice(0, 300)); await shot('error_' + trail); }
      if (!after.length) { broken.push(`${trail}: blank page`); note('BLANK', trail); await shot('blank_' + trail); }
      const same = key(after) === before && page.url() === url;
      if (same && b.on && (await page.screenshot()).toString('base64') === pic) note('nothing happened', trail);
      return { changed: !same, after };
    };

    for (const b of first) {
      if (Date.now() - t0 > BUDGET) { note('out of time', b.label); break; }
      if (key(await labels(page)) !== home || !page.url().includes(path === 'editor' || path === 'registration' ? '' : path)) { await start(); home = key(await labels(page)); }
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
    note('end', '', `${Math.round((Date.now() - t0) / 1000)} s`);
    expect(broken, 'went blank').toEqual([]);
  });
}
