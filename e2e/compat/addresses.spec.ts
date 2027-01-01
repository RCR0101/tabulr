import type { Browser, Page } from '@playwright/test';
import { expect, labels, laterVisit, open, seen, tap, test } from './app';
import { list, put, student } from './seed';

/** Pages with addresses of their own, backups, and finding a clash. */

const tall = (page: Page) => page.setViewportSize({ width: page.viewportSize()!.width, height: 2200 });
const at = (page: Page, path: string) => expect.poll(() => new URL(page.url()).pathname, { timeout: 20_000 }).toBe(path);
const EDITOR = /^(Register|Registration)$/;
const BACK = /^Back( Back)?$/;
/** The same address again, as a reload or a bookmark opens it. */
async function reload(page: Page, browser: Browser, user: string) {
  const path = new URL(page.url()).pathname;
  await page.waitForTimeout(500);
  const later = await laterVisit(page, browser);
  await tall(later);
  await open(later, path, user);
  return later;
}
async function plan(page: Page, user: string) {
  await tall(page);
  await open(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await seen(page, EDITOR);
  await at(page, '/timetables/t1');
}

test.beforeEach(({ user }) => student(user, { currentSections: true }));

test('a timetable has an address: Back, Forward and a reload all know it', async ({ page, browser, user }) => {
  await plan(page, user);
  await page.waitForTimeout(1500);
  await page.goBack();
  await seen(page, /^New timetable$/);
  await at(page, '/timetables');
  await page.goForward();
  await seen(page, EDITOR);
  await at(page, '/timetables/t1');
  const later = await reload(page, browser, user);
  await seen(later, EDITOR);
  await at(later, '/timetables/t1');
  await tap(later, BACK);
  await seen(later, /^New timetable$/);
  await at(later, '/timetables');
});

test('Registration opens again on a reload, and Back leads to its timetable', async ({ page, browser, user }) => {
  await plan(page, user);
  await tap(page, EDITOR);
  await seen(page, /^Remaining \(2\)/);
  await at(page, '/timetables/t1/register');
  await tap(page, /^Got it on ERP$/);
  await seen(page, /1 \/ 2/);
  const later = await reload(page, browser, user);
  await seen(later, /^Remaining \(1\)/);
  await seen(later, /1 \/ 2/);
  await later.waitForTimeout(1500);
  await later.goBack();
  await at(later, '/timetables/t1');
  await expect.poll(async () => (await labels(later)).some((l) => /^Remaining/.test(l))).toBe(false);
  await seen(later, EDITOR);
  await later.waitForTimeout(1000);
  await later.goForward();
  await seen(later, /^Remaining \(1\)/);
});

test('a course can be linked to, and Back leaves it', async ({ page, user }) => {
  await tall(page);
  await open(page, '/course/CS_F212', user);
  await seen(page, /Database Systems/);
  await seen(page, /^Past papers & notes$/);
  await at(page, '/course/CS_F212');
  await tap(page, BACK);
  await seen(page, /^New timetable$/);
  await at(page, '/timetables');
});

test('Back asks before losing changes, and Stay keeps them and the address', async ({ page, user }) => {
  await plan(page, user);
  await page.waitForTimeout(6500); // its notice has come and gone
  const now = await labels(page);
  const phone = now.some((l) => /^Tuesday, /.test(l));
  if (phone) { await tap(page, /^Tuesday, /); await page.waitForTimeout(1000); }
  if (phone || now.some((l) => /^Remove /.test(l))) await tap(page, /^Remove /);
  else { await tap(page, /^CS F211 L1/); await tap(page, /^Remove( |$)/); }
  await seen(page, /^Save( timetable)?$/);
  await page.waitForTimeout(1000);
  await page.goBack();
  await seen(page, /changes you haven.t saved/);
  await tap(page, /^Stay$/);
  await seen(page, /^Save( timetable)?$/);
  await at(page, '/timetables/t1');
  await page.waitForTimeout(1000);
  await page.goBack();
  await seen(page, /changes you haven.t saved/);
  await tap(page, / without saving$/);
  await seen(page, /^New timetable$/);
  await at(page, '/timetables');
  expect(JSON.stringify(await list(`users/${user}H/timetables`))).toContain('CS F211'); // nothing was saved
});

const section = (id: string, days: string[], hour: number) => ({
  sectionId: id, type: 'L', instructor: 'Test Teacher', room: 'F101', schedule: [{ days, hours: [hour] }],
});
const backup = (sections: object[]) => JSON.stringify({ version: '1.0', timetable: {
  id: 't1', name: 'Plan A', campus: 'hyderabad', creditBasis: 'units', projectCount: 0, courses: [], selectedSections: sections } });

test('a backup file comes back as one more timetable, clash and all', async ({ page, browser, user }) => {
  await tall(page);
  await open(page, '/timetables', user);
  const pick = async (body: string) => {
    await tap(page, /^Import$/);
    const [chooser] = await Promise.all([page.waitForEvent('filechooser'), tap(page, /^Backup file \(\.tt\)$/)]);
    await chooser.setFiles({ name: 'plan.tt', mimeType: 'application/octet-stream', buffer: Buffer.from(body) });
  };
  await pick('not a backup');
  await seen(page, /That is not a Tabulr backup/);
  await tap(page, /^OK$/);
  await page.waitForTimeout(600);
  // CS F211 L2 and CS F212 L1 share an hour.
  await pick(backup([
    { courseCode: 'CS F211', sectionId: 'L2', section: section('L2', ['M', 'W', 'F'], 3) },
    { courseCode: 'CS F212', sectionId: 'L1', section: section('L1', ['M', 'W', 'F'], 3) },
  ]));
  await seen(page, /^2 saved plans$/);
  await expect.poll(async () => (await list(`users/${user}H/timetables`)).length).toBe(2);
  const saved = JSON.stringify(await list(`users/${user}H/timetables`));
  expect(saved).toContain('"L2"');
  const later = await reload(page, browser, user);
  await seen(later, /^2 saved plans$/);
});

test('pressing a clash shows it on the week', async ({ page, user }) => {
  const now = '2026-12-24T00:00:00.000Z';
  const pick = (courseCode: string, id: string) => ({ courseCode, sectionId: id, section: { ...section(id, [], 3), type: 'SectionType.L', schedule: [{ days: ['DayOfWeek.M', 'DayOfWeek.W', 'DayOfWeek.F'], hours: [3] }] } });
  await put(`users/${user}H/timetables/t1`, { timetableData: { id: 't1', name: 'Plan A', createdAt: now, updatedAt: now, campus: 'hyderabad', term: '2026-2027_sem2', clashWarnings: [], selectedSections: [pick('CS F211', 'L2'), pick('CS F212', 'L1')] } });
  await plan(page, user);
  await page.waitForTimeout(6500);
  // Somewhere else first, on a phone.
  const phone = (await labels(page)).some((l) => /^Saturday, /.test(l));
  if (phone) {
    await tap(page, /^Saturday, /);
    await seen(page, /No classes on Saturday/);
  }
  await tap(page, /^This timetable has 1 class clash/);
  await tap(page, /CS F211 L2 and CS F212 L1 clash/);
  await seen(page, /CS F211 L2, 10:00/);
  await seen(page, /CS F212 L1, 10:00/);
  if (phone) await expect.poll(async () => (await labels(page)).some((l) => /No classes on Saturday/.test(l))).toBe(false);
});
