import { expect, FAILED, labels, laterVisit, middle, open, seen, tap, test } from './app';
import { list, put, student } from './seed';

const PAGES = [
  'timetables', 'calendar', 'free-slots', 'cgpa', 'exam-seating', 'acad-drives', 'professors', 'announcements', 'minors',
  'faq', 'bug-report', 'sample-timetables', 'course-guide', 'catalog', 'degree-audit', 'electives', 'compare', 'credits', 'guide', 'profile',
];

/** These read the drives Worker and GitHub, which tests can't reach, or explain error messages. */
const OUTSIDE = ['acad-drives', 'credits', 'guide', 'faq'];

/** What each page shows only once the student's own or the campus's data is in. */
const SAVED: Record<string, RegExp> = {
  timetables: /^Plan A/, catalog: /^CS F212/, 'free-slots': /^Plan A$/,
  calendar: /Plan A/, announcements: /Plan A/, 'exam-seating': /in \d+ days/, minors: /Data Science/, compare: /two timetables/,
};

for (const path of PAGES) {
  test(`page ${path}`, async ({ page, user }) => {
    await student(user);
    await open(page, `/${path}`, user);
    // Something to read, not just an empty frame.
    await expect.poll(async () => new Set(await labels(page)).size, { timeout: 25_000 }).toBeGreaterThan(1);
    await page.waitForTimeout(1500);
    if (!OUTSIDE.includes(path)) expect((await labels(page)).filter((l) => FAILED.test(l))).toEqual([]);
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
  await tap(page, new RegExp(`^Minor ${user}`)); // what it is about is in its details
  await seen(page, /Old words here/);
  await expect.poll(() => page.evaluate(() => localStorage.getItem('flutter.fs_cache_minors_catalog') ?? '')).toContain(user);
  await save('New words here', `2020-01-01 ${user}`);
  const later = await laterVisit(page, browser, { viewport });
  await open(later, '/minors', user);
  await tap(later, new RegExp(`^Minor ${user}`)); // what it is about is in its details
  await seen(later, /New words here/);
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

test('Back closes what a guest opened, and stays on the site', async ({ page }) => {
  await open(page, '/');
  await tap(page, /^Continue as Guest$/);
  await tap(page, /^Skip/);
  for (let i = 0; i < 2; i++) {
    await tap(page, /^Pick courses myself/);
    await page.waitForTimeout(1500);
    await page.goBack();
    await seen(page, /^Start your timetable/);
  }
});

test('a guest who left without saving is offered the week back', async ({ page }) => {
  page.on('dialog', (d) => d.accept());
  await open(page, '/');
  await tap(page, /^Continue as Guest$/);
  await tap(page, /^Skip/);
  await tap(page, /^Pick courses myself/);
  await tap(page, /^CS F211 /);
  await tap(page, /^Add$/);
  await seen(page, /^Remove$/);
  await page.goto('about:blank');
  await open(page, '/');
  await tap(page, /^Continue as Guest$/);
  await seen(page, /changes that weren.t saved/);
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

/** What a page says when there is nothing to show, which is untrue while the server can't be asked. */
const NOTHING = /^No .*(yet|listed|found|published)$|^0 (saved|people)|You need two timetables|Set your branch first|once you have a timetable|^Nothing coming up/i;

for (const [how, path] of [
  ...PAGES.map((p) => ['refuses', p]),
  ...PAGES.map((p) => ['never answers', p]),
]) {
  test(`recovers ${path} after the server ${how}`, async ({ page, user, isMobile }, info) => {
    test.skip(how === 'never answers' && !['Chrome', 'iPhone'].includes(info.project.name), 'the waiting is ours, not the browser\'s');
    await student(user);
    let down = true;
    const stuck: (() => void)[] = [];
    await page.route(/127\.0\.0\.1:8181/, async (r) => {
      if (!down) return r.continue();
      if (how === 'refuses') return r.abort();
      await new Promise<void>((done) => stuck.push(done));
      await r.abort().catch(() => {}); // given up on by then
    });
    await open(page, `/${path}`, user);
    await page.waitForTimeout(how === 'refuses' ? 12_000 : 30_000);
    if (!OUTSIDE.includes(path)) expect((await labels(page)).filter((l) => NOTHING.test(l))).toEqual([]);
    down = false;
    stuck.forEach((go) => go());
    // The connection is back: the page must load without a reload, by itself or
    // with the Retry it offers.
    await expect.poll(async () => {
      const now = await labels(page);
      const retry = OUTSIDE.includes(path) ? undefined : now.find((l) => /^(Retry|Try again)$/i.test(l));
      // It may recover by itself just before the tap.
      if (retry) await tap(page, new RegExp(`^${retry}$`)).catch(() => {});
      return !retry && (OUTSIDE.includes(path) || !now.some((l) => FAILED.test(l))) && new Set(now).size > 3;
    }, { timeout: 40_000, intervals: [2000] }).toBe(true);
    // A phone's calendar has no room for the timetable's name.
    if (SAVED[path] && !(path === 'calendar' && isMobile)) await seen(page, SAVED[path]);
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
