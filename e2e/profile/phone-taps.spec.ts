import { devices } from '@playwright/test';
import { open, tap, test } from '../compat/app';
import { student } from '../compat/seed';
import { planner } from './seed';

const { defaultBrowserType: _, ...phone } = devices['Pixel 7'];
test.use(phone);
const PAGES = ['timetables', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'acad-drives', 'professors', 'announcements', 'minors', 'faq', 'sample-timetables', 'course-guide', 'catalog', 'degree-audit', 'electives', 'compare', 'bug-report', 'profile'];

/** Lists what is hard to hit on a phone: anything tappable under 44 px. */
test('tap areas', async ({ page, user }) => {
  // Flutter tells a phone from a computer by this.
  await page.addInitScript(() => Object.defineProperty(navigator, 'platform', { get: () => 'Linux armv8l' }));
  await student(user);
  await planner(user);
  const small = () => page.evaluate(() => [...document.querySelectorAll('flt-semantics[flt-tappable], flt-semantics[role=button]')].map((e) => {
    const r = e.getBoundingClientRect();
    return { w: Math.round(r.width), h: Math.round(r.height), t: (e.getAttribute('aria-label') || e.textContent || '').trim().slice(0, 45) };
  }).filter((x) => x.w && x.h && (x.w < 44 || x.h < 44)));
  await open(page, '/timetables', user);
  await page.waitForTimeout(5000);
  for (const path of ['editor', ...PAGES]) {
    if (path === 'editor') await tap(page, /Plan A/);
    else await page.evaluate((p) => { history.pushState(null, '', p); dispatchEvent(new PopStateEvent('popstate', { state: null })); }, `/${path}`);
    await page.waitForTimeout(2500);
    if (path === 'editor') await page.screenshot({ path: 'test-results/editor-phone.png' });
    for (const x of await small()) console.log(`TAP ${path} ${x.w}x${x.h} ${x.t}`);
  }
});
