import type { Page } from '@playwright/test';
import { expect, labels, open, seen, tap, test } from './app';
import { list, student } from './seed';

/** The timetable editor under a thumb: at a phone's own size, nothing stretched. */

const picks = async (user: string) => (await list(`users/${user}H/timetables`))
  .flatMap((d) => (d.fields.timetableData.mapValue.fields.selectedSections.arrayValue.values ?? []).map((v: any) => v.mapValue.fields))
  .map((f: any) => `${f.courseCode.stringValue} ${f.sectionId.stringValue}`).sort();

async function editor(page: Page, user: string) {
  await open(page, '/timetables/t1', user);
  await seen(page, /^Register$/);
  await page.waitForTimeout(6500); // "Course data was updated" has come and gone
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
  await seen(page, /^Remove section$/);
});

test('a class moves to another section from its own details', async ({ page, user }) => {
  await editor(page, user);
  await tap(page, /^Monday, /);
  await page.waitForTimeout(800);
  await tap(page, /^CS F212 L1, |: CS F212 L1, /);
  await seen(page, /^Other sections$/);
  await tap(page, /^L2 · /);
  await tap(page, /^Use this week$/);
  await tap(page, /^Save timetable$/);
  await expect.poll(() => picks(user)).toEqual(['CS F211 L1', 'CS F212 L2']);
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
