import type { Page } from '@playwright/test';
import { expect, labels, middle, open, seen, tap, test, visitor } from './app';
import { list, put, student } from './seed';

/** The timetable editor under a thumb: at a phone's own size, nothing stretched. */

const picks = async (user: string) => (await list(`users/${user}H/timetables`))
  .flatMap((d) => (d.fields.timetableData.mapValue.fields.selectedSections.arrayValue.values ?? []).map((v: any) => v.mapValue.fields))
  .map((f: any) => `${f.courseCode.stringValue} ${f.sectionId.stringValue}`).sort();

async function editor(page: Page, user: string) {
  await open(page, '/timetables/t1', user);
  await seen(page, /^Register$/);
  await page.waitForTimeout(11_000); // "Course data was updated" has come and gone
}

test.beforeEach(async ({ user, isMobile }, info) => {
  test.skip(!isMobile || info.project.name === 'iPad', 'for phones');
  await student(user, { currentSections: true });
});

test('the whole week is on the screen at once', async ({ page, user }) => {
  await editor(page, user);
  await tap(page, /^Week$/);
  const width = page.viewportSize()!.width;
  // CS F211 meets on Tuesday, Thursday and Saturday, CS F212 on the others.
  await expect.poll(async () => page.evaluate((w) => [...document.querySelectorAll('flt-semantics-host *')]
    .filter((e) => /^CS F21[12] L1, /.test(e.getAttribute('aria-label') || (e.childElementCount ? '' : e.textContent) || ''))
    .map((e) => e.getBoundingClientRect()).filter((r) => r.left >= 0 && r.right <= w + 1 && r.width > 20).length, width)).toBe(6);
  await tap(page, /^CS F212 L1, /);
  await seen(page, /^Other sections$/);
  await seen(page, /^Remove$/);
});

test('a day opens in the week, and today says which class is on', async ({ page, user }) => {
  // A Friday in the semester, during CS F212. Without this, the holidays have nothing on.
  await page.clock.setFixedTime(new Date('2027-01-15T10:18:00+05:30'));
  await editor(page, user);
  await seen(page, /^Now, ends in 32 min: CS F212 L1, /);
  await tap(page, /^Week$/);
  const width = (day: RegExp) => page.evaluate((d) => [...document.querySelectorAll('flt-semantics-host [role=button]')]
    .filter((e) => new RegExp(d).test(e.getAttribute('aria-label') || e.textContent || '')).at(-1)?.getBoundingClientRect().width ?? 0, day.source);
  await expect.poll(async () => await width(/^Friday \(today\) ·/) > 2 * await width(/^Monday ·/)).toBe(true);
  await tap(page, /^Monday ·/);
  await expect.poll(async () => await width(/^Monday ·/) > 2 * await width(/^Friday \(today\) ·/)).toBe(true);
});

test('a class moves to another section from its own details', async ({ page, user }) => {
  await editor(page, user);
  await tap(page, /^Monday, /);
  await page.waitForTimeout(800);
  await tap(page, /^CS F212 L1, |: CS F212 L1, /);
  await seen(page, /^Other sections$/);
  await tap(page, /^L2 · /);
  await tap(page, /^Save timetable$/);
  await expect.poll(() => picks(user)).toEqual(['CS F211 L1', 'CS F212 L2']);
});

test('the tip over the week leaves by itself, for good', async ({ page, user }) => {
  await put(`users/${user}H/settings/preferences`, { userId: `${user}H`, completedTutorials: ['onboarding_skipped'], lastUpdated: '2026-12-24T00:00:00.000Z' });
  await open(page, '/timetables/t1', user);
  const tip = /^Tap a free hour to see what fits/;
  await seen(page, tip);
  await expect.poll(async () => (await labels(page)).some((l) => tip.test(l)), { timeout: 15_000 }).toBe(false);
  await expect.poll(async () => JSON.stringify((await list(`users/${user}H/settings`)).map((d) => d.fields.completedTutorials))).toContain('week_tip');
});

test('free time opens what can be done with it, and a removed class can come back', async ({ page, user }) => {
  await editor(page, user);
  await tap(page, /^Monday, /);
  await page.waitForTimeout(800);
  await tap(page, /^Free after /);
  await seen(page, /Prefer this hour free/);
  await tap(page, /^Close( Close)?$/);
  await page.waitForTimeout(800);
  await tap(page, /^Remove CS F212 L1$/);
  await tap(page, /^Undo$/); // the message's, drawn last
  await seen(page, /CS F212 L1, /);
});

test('searching keeps the unit total, and knows short names', async ({ page, user }) => {
  await editor(page, user);
  await tap(page, /^Courses$/);
  await page.waitForTimeout(1200);
  await seen(page, /6\/25 units/);
  await tap(page, /^Search courses/);
  await page.waitForTimeout(400);
  await page.keyboard.type('dsa', { delay: 40 });
  await seen(page, /^Catalog 1$/);
  await seen(page, /^CS F211/);
  expect((await labels(page)).some((l) => /6\/25 units/.test(l))).toBe(true);
});

test('the timetables come before anything else needs scrolling', async ({ page, user }) => {
  await open(page, '/timetables', user);
  await seen(page, /^New timetable$/);
  const top = await page.evaluate(() => [...document.querySelectorAll('flt-semantics-host [aria-label], flt-semantics-host *')]
    .filter((e) => /^Plan A/.test(e.getAttribute('aria-label') || (e.childElementCount ? '' : e.textContent) || '')).at(-1)?.getBoundingClientRect().top ?? 9999);
  expect(top).toBeLessThan(page.viewportSize()!.height * 0.45);
});

// A phone shows its keyboard only when a tap gives the box focus. Flutter skips
// that for a box that has it already, so it took two taps.
test('a tap on a box that already has focus asks for the keyboard again', async ({ page, browser, user }) => {
  await open(page, '/exam-seating', user);
  const [x, y] = await middle(page, /^Student ID$/);
  // The labels of a screen reader change how boxes take focus; most phones have none.
  const plain = await visitor(browser);
  await plain.addInitScript(() => {
    const focus = HTMLElement.prototype.focus;
    HTMLElement.prototype.focus = function (...a: any[]) {
      if (this.tagName === 'INPUT') (window as any).asked = ((window as any).asked ?? 0) + 1;
      return focus.apply(this, a as any);
    };
  });
  await plain.goto(`/exam-seating?e2e_user=${user}@hyderabad.bits-pilani.ac.in`, { waitUntil: 'commit' });
  await plain.locator('#loading').waitFor({ state: 'detached', timeout: 60_000 });
  await plain.addStyleTag({ content: '.firebase-emulator-warning { display: none !important }' });
  await plain.waitForTimeout(3000);
  const box = () => plain.evaluate(() => {
    let e: any = document.activeElement;
    while (e?.shadowRoot?.activeElement) e = e.shadowRoot.activeElement;
    return e?.tagName === 'INPUT' ? e.value as string : null;
  });
  // Without labels nothing says when the page is ready: tap until it answers.
  await expect(async () => {
    await plain.touchscreen.tap(x, y);
    await expect.poll(box, { timeout: 3_000 }).toBe('');
  }).toPass({ timeout: 40_000 });
  await plain.keyboard.type('2023', { delay: 40 });
  await plain.waitForTimeout(500);
  await plain.evaluate(() => { (window as any).asked = 0; });
  await plain.touchscreen.tap(x, y);
  await expect.poll(() => plain.evaluate(() => (window as any).asked as number)).toBeGreaterThan(0);
  await plain.keyboard.press('End');
  await plain.keyboard.type('A7', { delay: 40 });
  await expect.poll(box).toBe('2023A7');
});
