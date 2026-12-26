import type { Browser, BrowserContextOptions, Page } from '@playwright/test';
import { expect, FAILED, fence, labels, middle, open, seen, tap, test } from './app';
import { list, put, student } from './seed';

const PAGES = [
  'timetables', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'acad-drives', 'professors', 'announcements', 'minors',
  'faq', 'bug-report', 'sample-timetables', 'course-guide', 'catalog', 'degree-audit', 'electives', 'compare', 'credits', 'guide', 'profile',
];

/** The same device storage, but not the remembered sign-in, which would go to the real server. */
async function laterVisit(page: Page, browser: Browser, options: BrowserContextOptions = {}) {
  const device = await page.context().storageState();
  for (const o of device.origins) o.localStorage = o.localStorage.filter((e) => !e.name.startsWith('firebase:'));
  const again = await browser.newContext({ ...options, storageState: device });
  await page.context().close();
  await fence(again);
  return again.newPage();
}

for (const path of PAGES) {
  test(`page ${path}`, async ({ page, user }) => {
    await student(user);
    await open(page, `/${path}`, user);
    // Something to read, not just an empty frame.
    await expect.poll(async () => new Set(await labels(page)).size, { timeout: 25_000 }).toBeGreaterThan(1);
    await page.waitForTimeout(1500);
    // These read the drives Worker and GitHub, which tests can't reach.
    if (!['acad-drives', 'credits', 'guide'].includes(path)) expect((await labels(page)).filter((l) => FAILED.test(l))).toEqual([]);
    expect(new URL(page.url()).pathname).toBe(`/${path}`);
  });
}

test('first sign-in: the tour shows, skips, and one timetable is made', async ({ page, user }) => {
  await open(page, '/timetables', user);
  await tap(page, /^Skip$/);
  await expect.poll(async () => (await labels(page)).some((l) => /^Skip$/.test(l))).toBe(false);
  await page.waitForTimeout(1000); // the tour takes taps while it fades
  await tap(page, /^New timetable$/);
  await seen(page, /^(Create|Cancel)$/);
  expect(await list(`users/${user}H/timetables`)).toHaveLength(1);
});

test('a course that no longer runs is taken off, and says so', async ({ page, user }) => {
  await student(user);
  await open(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await seen(page, /1 course removed/);
  await seen(page, /OLD F999/);
  await expect.poll(async () => JSON.stringify(await list(`users/${user}H/timetables`))).not.toContain('OLD F999');
  expect(JSON.stringify(await list(`users/${user}H/timetables`))).toContain('CS F211');
});

test('dragging a class onto another section switches to it', async ({ page, user, isMobile }, info) => {
  test.skip(isMobile || info.project.name === 'iPad', 'touch holds first, which the widget tests cover');
  await student(user);
  await open(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await tap(page, /^Got it$/);
  await page.mouse.move(...await middle(page, /^CS F211 L1, /));
  await page.mouse.down();
  const [x, y] = await middle(page, /^CS F211 L1, /);
  await page.mouse.move(x + 15, y + 5, { steps: 4 });
  await page.mouse.move(...await middle(page, /^Switch to L2/), { steps: 8 });
  await page.mouse.up();
  await seen(page, /^CS F211 L2, /);
  expect((await labels(page)).filter((l) => /^(CS F211 L1, |Switch to )/.test(l))).toEqual([]);
});

test('a later visit shows what an admin just changed', async ({ page, browser, user }) => {
  await student(user);
  // Stamps from long ago: the student's clock must not matter.
  const save = async (description: string, lastUpdated: string) => {
    await put(`minors/${user}`, { name: `Minor ${user}`, description, groups: [], status: 'verified' });
    await put('admin_metadata/minors', { lastUpdated });
  };
  await save('Old words here', `2020-01-02 ${user}`);
  // Tall, as the other browsers add their own minors to the same list.
  const viewport = { width: 1000, height: 3000 };
  await page.setViewportSize(viewport);
  await open(page, '/minors', user);
  await seen(page, new RegExp(`Minor ${user}.*Old words here`));
  await expect.poll(() => page.evaluate(() => localStorage.getItem('flutter.fs_cache_minors_catalog') ?? '')).toContain(user);
  await save('New words here', `2020-01-01 ${user}`);
  const later = await laterVisit(page, browser, { viewport });
  await open(later, '/minors', user);
  await seen(later, new RegExp(`Minor ${user}.*New words here`));
});

test('signing in works while a signed-out tab is open', async ({ page, context, user }) => {
  await student(user);
  await open(page, '/');
  await seen(page, /Continue as Guest/);
  const second = await context.newPage();
  await open(second, '/timetables', user);
  await seen(second, /^Plan A/);
});

test('a personal Google account opens a shared timetable', async ({ page, user }) => {
  await put(`shared_timetables/${user}-share`, {
    name: 'From a friend', ownerName: 'A Friend', ownerId: 'Ab3Ab3Ab3Ab3Ab3Ab3Ab3Ab3Ab3Z', campus: 'hyderabad', creditBasis: 'units', createdAt: null,
    sections: [{ courseCode: 'CS F211', sectionId: 'L1', section: { sectionId: 'L1', type: 'SectionType.L', instructor: 'Test Teacher', room: 'F101', schedule: [{ days: ['DayOfWeek.M'], hours: [3] }] } }],
  });
  await open(page, `/s/${user}-share?e2e_user=${user}@gmail.com`);
  await seen(page, /From A Friend, hyderabad/);
  await seen(page, /^Add timetable$/);
});

test('a guest timetable is still there after a reload', async ({ page }) => {
  const stored = () => page.evaluate(() => Object.keys(localStorage).filter((k) => /^flutter\.timetable_\d+$/.test(k)));
  const enter = async () => { await open(page, '/'); await tap(page, /^Continue as Guest$/); await expect.poll(stored).not.toEqual([]); };
  await enter();
  const before = await stored();
  await enter();
  expect(await stored()).toEqual(before);
});

test('search, then Back', async ({ page, user }) => {
  await student(user);
  await open(page, '/catalog', user);
  await seen(page, /^CS F212/);
  await tap(page, /^(Search \d+ courses|Name, code)/);
  // Safari drops keys typed just after a click, for longer on a slow machine: type again until they land.
  await expect(async () => {
    await page.keyboard.press('ControlOrMeta+A');
    await page.keyboard.type('CS F212');
    await expect.poll(async () => (await labels(page)).some((l) => /^HSS F222/.test(l)), { timeout: 5_000 }).toBe(false);
  }).toPass({ timeout: 40_000 });
  await seen(page, /^CS F212/);
});

for (const path of ['timetables', 'catalog', 'electives', 'cgpa', 'calendar', 'professors']) {
  test(`recovers ${path}`, async ({ page, user }) => {
    await student(user);
    let down = true;
    await page.route(/127\.0\.0\.1:8181/, (r) => (down ? r.abort() : r.continue()));
    await open(page, `/${path}`, user);
    await page.waitForTimeout(12_000);
    down = false;
    // The connection is back: the page must load without a reload, by itself or
    // with the Retry it offers.
    await expect.poll(async () => {
      const now = await labels(page);
      const retry = now.find((l) => /^(Retry|Try again)$/i.test(l));
      // It may recover by itself just before the tap.
      if (retry) await tap(page, new RegExp(`^${retry}$`)).catch(() => {});
      return !retry && !now.some((l) => FAILED.test(l)) && new Set(now).size > 9;
    }, { timeout: 30_000, intervals: [2000] }).toBe(true);
    if (path === 'timetables') await seen(page, /^Plan A/);
    if (path === 'catalog') await seen(page, /^CS F212/);
  });
}

test('a timetable saved offline is kept, and syncs later', async ({ page, browser, user }) => {
  await student(user);
  await open(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await tap(page, /^Got it$/);
  await expect.poll(async () => (await labels(page)).some((l) => /^(Got it|Scrim)$/.test(l))).toBe(false);
  await page.waitForTimeout(1000); // it takes taps while it slides away
  await page.context().route(/127\.0\.0\.1:8181/, (r) => r.abort());
  // Phones show one day at a time (the class is on Tuesday), and tablets remove
  // a class from its details.
  const now = await labels(page);
  const phone = now.some((l) => /^Tuesday, /.test(l));
  if (phone) { await tap(page, /^Tuesday, /); await page.waitForTimeout(1000); } // the day slides in
  if (phone || now.some((l) => /^Remove /.test(l))) await tap(page, /^Remove /);
  else { await tap(page, /^CS F211 L1/); await tap(page, /^Remove( |$)/); }
  await tap(page, /^Save( timetable)?$/);
  await seen(page, /Saved on this device/);
  const later = await laterVisit(page, browser);
  await open(later, '/timetables', user);
  await expect.poll(async () => JSON.stringify(await list(`users/${user}H/timetables`)), { timeout: 20_000 }).not.toContain('CS F211');
});
