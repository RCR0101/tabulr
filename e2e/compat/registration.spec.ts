import type { Page } from '@playwright/test';
import { expect, FAILED, go, labels, middle, laterVisit, open, seen, tap, test } from './app';
import { list, put, student } from './seed';

/** Registration day: what a student does, and what can go wrong around them. */

const SERVER = /127\.0\.0\.1:8181/;
const ROW_L2 = /CS F212 L2 Database/;
const TWO = { currentSections: true };

const picks = async (user: string) => (await list(`users/${user}H/timetables`))
  .flatMap((d) => (d.fields.timetableData.mapValue.fields.selectedSections.arrayValue.values ?? []).map((v: any) => v.mapValue.fields))
  .map((f: any) => `${f.courseCode.stringValue} ${f.sectionId.stringValue}`).sort();
const marks = async (user: string) => (await list(`users/${user}H/student_plans`))
  .flatMap((d) => (d.fields.rows?.arrayValue.values ?? []).map((v: { stringValue: string }) => v.stringValue))
  .filter((row: string) => /^[+-]/.test(row)).sort();

/** Tall, so every button is on screen without scrolling, which phones here cannot do. */
const tall = (page: Page) => page.setViewportSize({ width: page.viewportSize()!.width, height: 2600 });

async function registration(page: Page, user: string) {
  await tall(page);
  await open(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await tap(page, /^(Register|Registration)$/);
  await seen(page, /^Remaining \(/);
}

/** Marks CS F212, the last section listed, as full and takes the repair. */
async function fullThenRepair(page: Page) {
  await tap(page, /^Full$/);
  await seen(page, /Weeks that still fit/);
  await tap(page, /^Use this week$/);
  await seen(page, ROW_L2);
}

test('a full section is repaired, saved, and still there on the next visit', async ({ page, browser, user }) => {
  await student(user, TWO);
  await registration(page, user);
  await fullThenRepair(page);
  await tap(page, /^Got it on ERP$/);
  await expect.poll(() => marks(user)).toEqual(['+CS F212 L2', '-CS F212 L1']);
  await tap(page, /^Save (current plan|selected timetable)$/);
  await expect.poll(() => picks(user)).toEqual(['CS F211 L1', 'CS F212 L2']);
  const later = await laterVisit(page, browser);
  await registration(later, user);
  await seen(later, /CS F212 L1 full/);
  await seen(later, ROW_L2);
  await seen(later, /won.t move this/);
});

test('the server goes down in the middle: marks and the plan are kept, and sync later', async ({ page, browser, user }) => {
  test.slow(); // four visits, and real waits for the connection
  await student(user, TWO);
  await registration(page, user);
  await seen(page, /Progress · Synced/);
  await page.context().route(SERVER, (r) => r.abort());
  await fullThenRepair(page);
  await tap(page, /^Got it on ERP$/);
  await seen(page, /won.t move this/);
  await tap(page, /^Save (current plan|selected timetable)$/);
  await seen(page, /Saved on this device/);
  await page.waitForTimeout(1000);
  // The student closes everything, and comes back while it is still down.
  const down = await laterVisit(page, browser);
  await down.context().route(SERVER, (r) => r.abort());
  await registration(down, user);
  await seen(down, ROW_L2);
  await seen(down, /won.t move this/);
  expect(await marks(user)).toEqual([]);
  await down.context().unroute(SERVER);
  await expect.poll(() => marks(user), { timeout: 60_000 }).toEqual(['+CS F212 L2', '-CS F212 L1']);
  // Coming back online does not throw them off the page they are working on.
  await down.waitForTimeout(5000);
  await seen(down, ROW_L2);
  const up = await laterVisit(down, browser);
  await open(up, '/timetables', user);
  await expect.poll(() => picks(user), { timeout: 30_000 }).toEqual(['CS F211 L1', 'CS F212 L2']);
});

test('the server refuses everyone: a returning student still has their week', async ({ page, browser, user }) => {
  await student(user, TWO);
  await registration(page, user);
  await tap(page, /^Got it on ERP$/);
  await expect.poll(() => marks(user)).toEqual(['+CS F212 L1']);
  const later = await laterVisit(page, browser);
  // What Firestore answers once a quota is used up.
  await later.context().route(SERVER, (r) => r.fulfill({
    status: 429, contentType: 'application/json', headers: { 'Access-Control-Allow-Origin': '*' },
    body: JSON.stringify([{ error: { code: 429, message: 'Quota exceeded.', status: 'RESOURCE_EXHAUSTED' } }]),
  }));
  await registration(later, user);
  await seen(later, /CS F212 L1 Database/);
  await seen(later, /won.t move this/);
});

test('a slow network: the refresh lands with Registration open, and nothing stops working', async ({ page, user }) => {
  await student(user, TWO);
  await tall(page);
  await open(page, '/timetables', user);
  await seen(page, /^Plan A/);
  await page.context().route(SERVER, async (r) => {
    await new Promise((done) => setTimeout(done, 2500));
    await r.continue().catch(() => {}); // the page may have gone
  });
  await tap(page, /^Plan A/);
  await tap(page, /^(Register|Registration)$/);
  await seen(page, /^Remaining \(/);
  await page.waitForTimeout(6000);
  await fullThenRepair(page);
  await tap(page, /^Got it on ERP$/);
  await seen(page, /won.t move this/);
  await expect.poll(() => marks(user), { timeout: 40_000 }).toEqual(['+CS F212 L2', '-CS F212 L1']);
});

test('a new student: from the first sign-in to a registered course', async ({ page, user }) => {
  await tall(page);
  await open(page, '/timetables', user);
  await tap(page, /^Skip$/);
  await expect.poll(async () => (await labels(page)).some((l) => /^Skip$/.test(l))).toBe(false);
  await page.waitForTimeout(1000); // the tour takes taps while it fades
  await tap(page, /^New timetable$/);
  await tap(page, /^Create$/); // and it opens
  await seen(page, /^(Register|Registration|Start your timetable.*)$/);
  if ((await labels(page)).includes('Courses')) { await tap(page, /^Courses$/); await page.waitForTimeout(1000); } // it slides up
  await tap(page, /^CS F211 Data/);
  await page.waitForTimeout(600); // the sections unfold
  await tap(page, /^Add$/); // the last one listed, L2
  await seen(page, /^Remove$|Selected: L2/);
  if ((await labels(page)).includes('Close course browser')) await tap(page, /^Close course browser$/);
  await tap(page, /^Save( timetable)?$/);
  await expect.poll(() => picks(user)).toEqual(['CS F211 L2']);
  await tap(page, /^(Register|Registration)$/);
  await tap(page, /^Got it on ERP$/);
  await seen(page, /1 \/ 1/);
  await expect.poll(() => marks(user)).toEqual(['+CS F211 L2']);
});

test('generated weeks can be made and used', async ({ page, user, isMobile }) => {
  await student(user, TWO);
  await tall(page);
  await open(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await tap(page, isMobile ? /^Build$/ : /^Generate$/);
  if (isMobile) await tap(page, /^Timetable Generator/);
  // The first time, three questions are enough.
  await tap(page, /^The 2 courses on my timetable/);
  await tap(page, /^Not before 9 AM$/);
  await tap(page, /^Doesn't matter$/);
  await seen(page, /^Options · [1-9]/);
  await seen(page, /^Option 1$/);
  // There and back: what Set up was showing is put back as it was.
  await tap(page, /^Set up$/);
  await seen(page, /^Most hours in a day/);
  if (!isMobile) { // phones in Playwright have no wheel
    await page.mouse.move(300, 500);
    await page.mouse.wheel(0, 400);
    await page.waitForTimeout(600);
  }
  await tap(page, /^Options · /);
  await seen(page, /^Option 1$/);
  await tap(page, /^Set up$/);
  await seen(page, /^Most hours in a day/);
  await tap(page, /^Options · /);
  // Two are put side by side, and one is picked from there.
  await tap(page, /^Compare$/);
  await tap(page, /^Next option$/);
  await seen(page, /^Option 2$/);
  await tap(page, /^Compare$/);
  await tap(page, /^Compare 2$/);
  await seen(page, /^What differs$|class(es)? differs?$/);
  await tap(page, /^Select$/);
  await tap(page, /^Save as new$/);
  await expect.poll(async () => (await list(`users/${user}H/timetables`)).length).toBe(2);
});

test('backups are chosen one section at a time, and are there when one fills up', async ({ page, browser, user }) => {
  await student(user, TWO);
  await registration(page, user);
  await tap(page, /^Practise$/);
  await seen(page, /^Did you get it\?$/);
  await tap(page, /^Got it$/);
  await page.waitForTimeout(500);
  await tap(page, /^Got it$/);
  await tap(page, /^Choose backups$/);
  await seen(page, /^If this fills up, what next\?$/);
  await tap(page, /^L2 /);
  await tap(page, /^Save( and next)?$/);
  await page.waitForTimeout(800);
  if (!(await labels(page)).some((l) => /ha(s|ve) a backup$/.test(l))) await tap(page, /^Skip$/);
  await seen(page, /ha(s|ve) a backup$/);
  await tap(page, /^Done$/);
  await seen(page, /Backups · L2/);
  const later = await laterVisit(page, browser);
  await registration(later, user);
  await seen(later, /Backups · L2/);
  expect((await labels(later)).filter((l) => /First time here|No backups yet/.test(l))).toEqual([]);
});

test('a shared timetable is added to your own', async ({ page, user }) => {
  await student(user, TWO);
  await put(`shared_timetables/${user}-share`, {
    name: 'From a friend', ownerName: 'A Friend', ownerId: 'Ab3Ab3Ab3Ab3Ab3Ab3Ab3Ab3Ab3Z', campus: 'hyderabad', creditBasis: 'units', createdAt: null,
    sections: [{ courseCode: 'CS F320', sectionId: 'L1', section: { sectionId: 'L1', type: 'SectionType.L', instructor: 'Test Teacher', room: 'F101', schedule: [{ days: ['DayOfWeek.M'], hours: [3] }] } }],
  });
  await open(page, `/s/${user}-share`, user);
  await tap(page, /^Add timetable$/);
  await seen(page, /^From a friend/);
  await expect.poll(() => picks(user)).toEqual(['CS F211 L1', 'CS F212 L1', 'CS F320 L1']);
});

test('the window beside ERP marks sections in the real app', async ({ page, user, isMobile }, info) => {
  test.skip(isMobile || info.project.name === 'iPad', 'needs a second window');
  await student(user, TWO);
  await registration(page, user);
  await seen(page, /Progress · Synced/);
  const [erp] = await Promise.all([page.context().waitForEvent('page'), tap(page, /^Open a separate window for split screen$/)]);
  await erp.getByRole('combobox').selectOption('CS F212 L1');
  await erp.getByRole('button', { name: /^Full/ }).click();
  await expect.poll(() => marks(user)).toEqual(['-CS F212 L1']);
  // The repair is taken in the app, and the window follows.
  await tap(page, /^Use this week$/);
  await expect(erp.getByRole('combobox')).toContainText('L2');
  await erp.getByRole('combobox').selectOption('CS F212 L2');
  await erp.getByRole('button', { name: '✓ Got it' }).click();
  await expect.poll(() => marks(user)).toEqual(['+CS F212 L2', '-CS F212 L1']);
});

test('a closed course is swapped for the backup chosen earlier, in one tap', async ({ page, browser, user }) => {
  await student(user, TWO);
  await put(`users/${user}H/settings/preferences`, {
    userId: `${user}H`, completedTutorials: ['onboarding_skipped'], lastUpdated: '2026-12-24T00:00:00.000Z',
    electiveBackups: { 'CS F212': ['HSS F222'] },
  });
  await registration(page, user);
  await seen(page, /Backups · HSS F222/);
  await tap(page, /^Rank backups for CS F212 L1$/);
  await seen(page, /^1 HSS F222 · /);
  await tap(page, /^L2 /); // a section is tried before another course
  await tap(page, /^Save backups$/);
  // The course backup stays in the group header and L2 belongs to the section.
  await seen(page, /Backups · HSS F222/);
  await seen(page, /Backups · L2/);
  await tap(page, /^Full$/);
  await tap(page, /^Swap to HSS F222$/);
  await seen(page, /HSS F222 L1 Linguistics/);
  await expect.poll(() => marks(user)).toEqual(['-CS F212 L1']);
  await tap(page, /^Got it on ERP$/);
  await tap(page, /^Save (current plan|selected timetable)$/);
  await expect.poll(() => picks(user)).toEqual(['CS F211 L1', 'HSS F222 L1']);
  const later = await laterVisit(page, browser);
  await registration(later, user);
  await seen(later, /HSS F222 L1 Linguistics/);
  await seen(later, /won.t move this/);
});

test('the window beside ERP swaps a full section for its backup', async ({ page, user, isMobile }, info) => {
  test.skip(isMobile || info.project.name === 'iPad', 'needs a second window');
  await student(user, TWO);
  await registration(page, user);
  await tap(page, /^Rank backups for CS F212 L1$/);
  await tap(page, /^L2 /);
  await tap(page, /^Save backups$/);
  await seen(page, /Backups · L2/);
  const [erp] = await Promise.all([page.context().waitForEvent('page'), tap(page, /^Open a separate window for split screen$/)]);
  await erp.getByRole('combobox').selectOption('CS F212 L1');
  await erp.getByRole('button', { name: /^Full/ }).click();
  await erp.getByRole('button', { name: 'Swap to L2' }).click();
  await expect(erp.getByRole('combobox')).toHaveValue('CS F212 L2');
  await erp.getByRole('button', { name: '✓ Got it' }).click();
  await expect.poll(() => marks(user)).toEqual(['+CS F212 L2', '-CS F212 L1']);
});

/** The device's clock, moved. Everything else runs as usual. */
const clock = (page: Page, now: string) => page.context().addInitScript((at) => {
  const ahead = at - Date.now(), Real = Date;
  // @ts-ignore
  globalThis.Date = class extends Real {
    constructor(...a: any[]) { a.length ? super(...(a as [])) : super(Real.now() + ahead); }
    static now() { return Real.now() + ahead; }
  };
}, Date.parse(now));

for (const [name, now] of [
  ['the morning of registration', '2027-01-05T08:55:00+05:30'],
  ['a minute before midnight', '2027-01-05T23:59:20+05:30'],
  ['the first day of class', '2027-01-07T07:55:00+05:30'],
  ['the last compre', '2027-05-18T13:55:00+05:30'],
  ['after the semester', '2027-06-20T12:00:00+05:30'],
  ['a phone whose clock is a year slow', '2025-12-28T10:00:00+05:30'],
]) test(`every planning page works on ${name}`, async ({ page, browser, user }, info) => {
  test.skip(!['Chrome', 'Firefox', 'iPhone'].includes(info.project.name), 'one browser per engine is enough for clocks');
  await clock(page, now);
  await student(user, TWO);
  await registration(page, user);
  await fullThenRepair(page);
  await expect.poll(() => marks(user)).toEqual(['-CS F212 L1']);
  await page.waitForTimeout(500);
  const later = await laterVisit(page, browser);
  await clock(later, now);
  for (const path of ['calendar', 'free-slots', 'exam-seating', 'electives', 'degree-audit']) {
    if (path === 'calendar') await open(later, `/${path}`, user);
    else await go(later, path);
    await expect.poll(() => new URL(later.url()).pathname).toBe(`/${path}`);
    await expect.poll(async () => new Set(await labels(later)).size, { message: path, timeout: 25_000 }).toBeGreaterThan(5);
    await later.waitForTimeout(1200);
    expect((await labels(later)).filter((l) => FAILED.test(l)), path).toEqual([]);
  }
});
