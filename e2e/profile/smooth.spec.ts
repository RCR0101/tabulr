import type { Page } from '@playwright/test';
import { open, seen, tap, test } from '../compat/app';
import { put, student } from '../compat/seed';
import { courses, planner } from './seed';

/**
 * How smoothly things open and close. A screen draws every 17 ms; each line says the longest wait between two
 * pictures while something moved, and how many took over 34 ms (a visible stutter). The processor is slowed 4 times.
 */
const slower = Number(process.env.SLOWER ?? 4);
const week = [courses[0], courses[36], ...courses.slice(1, 5)]; // the first two clash

async function moving(page: Page, name: string, what: RegExp) {
  await seen(page, what);
  await page.waitForTimeout(700);
  await page.evaluate(() => {
    const w = window as any;
    w.__gaps = []; w.__on = true;
    let last = performance.now();
    const tick = (now: number) => { w.__gaps.push(now - last); last = now; if (w.__on) requestAnimationFrame(tick); };
    requestAnimationFrame((now) => { last = now; requestAnimationFrame(tick); });
  });
  await tap(page, what);
  if (process.env.PICTURES) for (const ms of [0, 60, 60]) {
    await page.waitForTimeout(ms);
    await page.screenshot({ path: `test-results/smooth/${name.replace(/\W+/g, '-')}-${Date.now()}.png` });
  }
  await page.waitForTimeout(700);
  const gaps: number[] = await page.evaluate(() => { const w = window as any; w.__on = false; return w.__gaps; });
  const worst = [...gaps].sort((a, b) => b - a);
  console.log(`SMOOTH ${name.padEnd(28)} worst ${worst.slice(0, 3).map((g) => Math.round(g)).join(', ').padEnd(14)} over 34 ms: ${gaps.filter((g) => g > 34).length}`);
}

test('smooth', async ({ page, user }) => {
  await student(user);
  await planner(user);
  await put(`users/${user}H/timetables/t1`, { timetableData: {
    id: 't1', name: 'Plan A', createdAt: '2026-12-24T00:00:00.000Z', updatedAt: '2026-12-24T00:00:00.000Z', campus: 'hyderabad', term: '2026-2027_sem2', clashWarnings: [],
    selectedSections: week.map((c) => ({ courseCode: c.course_code, sectionId: 'L1', section: c.sections[0] })),
  } });
  await open(page, '/timetables', user);
  await seen(page, /^Plan A/);
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: slower });
  await moving(page, 'collapse sidebar', /^Collapse sidebar$/);
  await moving(page, 'expand sidebar', /^Expand sidebar$/);
  await moving(page, 'switch workspace', /^Degree$/);
  await moving(page, 'switch tab', /^Electives$/);
  await moving(page, 'back to timetables', /^Timetables$/);
  await moving(page, 'open the editor', /^Plan A/);
  await seen(page, /class clash/);
  await seen(page, /class clash/);
  for (const n of [1, 2]) {
    await moving(page, `clashes open ${n}`, /class clash/);
    await moving(page, `clashes close ${n}`, /This timetable has/);
    await moving(page, `filters open ${n}`, /^Filters/);
    await moving(page, `filters close ${n}`, /^Filters/);
    await moving(page, `My Plan tab ${n}`, /^My Plan/);
    await moving(page, `Catalog tab ${n}`, /^Catalog/);
    await moving(page, `course browser close ${n}`, /^Collapse course browser$/);
    await moving(page, `course browser open ${n}`, /^Expand courses panel$/);
    await moving(page, `class details open ${n}`, /^EEE F201 L1, /);
    await moving(page, `class details close ${n}`, /^Close details$/);
    await tap(page, /^Filters/);
    for (const chip of [/^No 8 AM$/, /^No Saturday$/, /^Mornings only$/]) await moving(page, `filter ${chip.source.slice(1, -1)} ${n}`, chip);
    await tap(page, /^Turn all on$/);
    await tap(page, /^Filters/);
  }
});

test('options', async ({ page, user }) => {
  await student(user);
  await planner(user);
  await open(page, '/timetables/t1', user);
  await tap(page, /^Generate$/);
  await tap(page, /^Show all options$/);
  await tap(page, /^Use my timetable.s courses/);
  await tap(page, /^Generate Timetables$/);
  await seen(page, /^Next option$/);
  const cdp = await page.context().newCDPSession(page);
  await cdp.send('Emulation.setCPUThrottlingRate', { rate: slower });
  for (const n of [1, 2, 3]) await moving(page, `next option ${n}`, /^Next option$/);
  await moving(page, 'set up tab', /^Set up$/);
  await moving(page, 'options tab', /^Options/);
});
