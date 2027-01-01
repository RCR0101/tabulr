import type { BrowserContext, Page } from '@playwright/test';
import { expect, labels, laterVisit, open, seen, tap, test, visitor } from '../compat/app';
import { list, put, student } from '../compat/seed';
import { courses, planner } from '../profile/seed';

/** Registration day with everyone on at once. The server here is an emulator:
 *  it shows whether the app copes, not how fast Google's own servers are. */

const SERVER = /127\.0\.0\.1:8181/;
const DB = 'http://127.0.0.1:8181/v1/projects/demo-tabulr/databases/(default)/documents';

const marks = async (user: string) => (await list(`users/${user}H/student_plans`))
  .flatMap((d) => (d.fields.rows?.arrayValue.values ?? []).map((v: { stringValue: string }) => v.stringValue))
  .filter((row: string) => /^[+-]/.test(row)).sort();
const week = async (user: string) => (await list(`users/${user}H/timetables`))
  .flatMap((d) => (d.fields.timetableData.mapValue.fields.selectedSections.arrayValue.values ?? []).map((v: any) => v.mapValue.fields))
  .map((f: any) => `${f.courseCode.stringValue} ${f.sectionId.stringValue}`).sort();

async function account(id: string) {
  await student(id);
  await planner(id);
}

async function registration(page: Page, user: string) {
  await page.setViewportSize({ width: page.viewportSize()!.width, height: 4000 });
  await open(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await tap(page, /^(Register|Registration)$/);
  await seen(page, /^Remaining \(/);
}

/** Marks the section in row [n], counted from the top. At once: a student in a hurry waits for nothing. */
async function select(page: Page, n: number) {
  await seen(page, /^Got it on ERP$/);
  const [x, y] = await page.evaluate((i) => [...document.querySelectorAll('flt-semantics-host *')]
    .filter((e) => (e.getAttribute('aria-label') || (e.childElementCount ? '' : e.textContent) || '').trim() === 'Got it on ERP')
    .map((e) => e.getBoundingClientRect()).map((b) => [b.x + b.width / 2, b.y + b.height / 2])
    .sort((a, b) => a[1] - b[1])[i], n);
  await page.mouse.click(x, y, { delay: 40 });
}

/** Counts what a browser asks of each service. Log batches get an answer, or the app would keep them. */
async function count(context: BrowserContext) {
  const asked = { firestore: 0, functions: 0, workers: 0 }, logs: any[] = [];
  await context.route(/workers\.dev/, (r) => {
    if (/\/log$/.test(r.request().url())) logs.push(...r.request().postDataJSON().entries);
    return r.fulfill({ status: 200, contentType: 'application/json', body: '{"ok":true}', headers: { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*, authorization, content-type' } });
  });
  context.on('request', (r) => {
    if (SERVER.test(r.url())) asked.firestore++;
    else if (/127\.0\.0\.1:5999/.test(r.url())) asked.functions++;
    else if (/workers\.dev/.test(r.url())) asked.workers++;
  });
  return { asked, logs };
}

test('a normal visit stays off the services with a daily limit', async ({ page, user }) => {
  await account(user);
  const { asked, logs } = await count(page.context());
  await registration(page, user);
  await tap(page, /^Got it on ERP$/);
  await expect.poll(async () => (await marks(user)).length).toBe(1);
  await page.waitForTimeout(65_000);
  console.log('one visit:', JSON.stringify(asked));
  // All the Workers share 100,000 requests a day on the free plan.
  expect(logs).toEqual([]);
  expect(asked.workers).toBe(0);
  expect(asked.functions).toBeLessThanOrEqual(2);
  expect(asked.firestore).toBeLessThanOrEqual(60);
});

test('an outage does not make every open tab flood the log', async ({ page, browser, user }) => {
  await account(user);
  const { asked, logs } = await count(page.context());
  await registration(page, user);
  const before = asked.firestore;
  await page.context().route(SERVER, (r) => r.abort());
  await tap(page, /^Got it on ERP$/);
  await page.waitForTimeout(2 * 60_000);
  console.log('two minutes of outage:', JSON.stringify({ ...asked, firestore: asked.firestore - before }), JSON.stringify(logs.map((l) => `${l.category}: ${l.message}`)));
  expect(asked.workers).toBeLessThanOrEqual(4);
  await page.context().unroute(SERVER);
  await expect.poll(async () => (await marks(user)).length).toBe(1);

  // And the student who keeps reloading.
  let sent = 0, now = page;
  for (let i = 0; i < 3; i++) {
    now = await laterVisit(now, browser);
    const again = await count(now.context());
    await now.context().route(SERVER, (r) => r.abort());
    await open(now, '/timetables', user);
    await now.waitForTimeout(40_000);
    sent += again.asked.workers;
    console.log('a reload:', JSON.stringify(again.asked), JSON.stringify(again.logs.map((l) => `${l.category}: ${l.message}`)));
  }
  expect(sent).toBeLessThanOrEqual(9);
});

test('a slow server that drops one request in eight loses nothing', async ({ page, user }) => {
  await account(user);
  let n = 0;
  await page.context().route(SERVER, async (r) => {
    n++;
    await new Promise((done) => setTimeout(done, 300 + (n * 7919) % 2700));
    await (n % 8 ? r.continue() : r.abort()).catch(() => {}); // the page may have gone
  });
  await registration(page, user);
  for (let i = 0; i < 3; i++) await select(page, i);
  await seen(page, /^3 \/ 12|3 \/ 12 selected/);
  // The course list gets through too, though it may need asking for again.
  const began = Date.now();
  await expect.poll(async () => (await labels(page)).some((l) => /direct backup/.test(l)), { message: 'backups shown', timeout: 180_000 }).toBe(true);
  console.log(`backups ${Math.round((Date.now() - began) / 1000)} s after the marks`);
  await expect.poll(async () => (await marks(user)).length, { timeout: 120_000 }).toBe(3);
});

test('eight students register while hundreds more load and save', async ({ page, browser, user, isMobile }) => {
  test.skip(isMobile, 'the same crowd');
  const first = Number(user.slice(5));
  const crowd = Array.from({ length: 8 }, (_, i) => `f2023${String((first + i * 37) % 1_000_000).padStart(6, '0')}`);
  await Promise.all(crowd.map(account));
  const pages = [page, ...(await Promise.all(crowd.slice(1).map(() => visitor(browser))))];

  // Everyone else: each reads the course list and saves a week, over and over.
  let on = true, rounds = 0, failed = 0;
  const others = Array.from({ length: 200 }, async (_, i) => {
    while (on) {
      try {
        const r = await fetch(`${DB}/campuses/hyderabad/catalog/timetable`, { headers: { Authorization: 'Bearer owner' } });
        await r.arrayBuffer();
        await put(`users/f2019${String(i).padStart(4, '0')}H/timetables/t1`, { timetableData: { id: 't1', name: `Other ${rounds}` } });
        rounds++;
      } catch { failed++; }
    }
  });
  const began = Date.now();
  try {
    await Promise.all(pages.map(async (p, i) => {
      await registration(p, crowd[i]);
      for (let k = 0; k <= i % 4; k++) await select(p, k);
      await expect.poll(async () => (await marks(crowd[i])).length, { message: `student ${i}`, timeout: 120_000 }).toBe((i % 4) + 1);
    }));
  } finally {
    on = false;
    await Promise.all(others);
  }
  console.log(`${pages.length} students done in ${Math.round((Date.now() - began) / 1000)} s, beside ${rounds} other loads and saves (${failed} failed)`);
  // Each student's week is still their own.
  const mine = (await week(crowd[0])).join();
  for (const id of crowd) expect((await week(id)).join()).toBe(mine);
});

test('fast, repeated taps leave the marks right', async ({ page, user }) => {
  await account(user);
  await registration(page, user);
  const total = (await week(user)).length;
  // As fast as someone in a hurry: never waiting for the server.
  for (let i = 0; i < total; i++) await select(page, i);
  await expect.poll(async () => (await marks(user)).filter((m: string) => m[0] === '+').length, { timeout: 90_000 }).toBe(total);
});

test('forty timetables on a slow device', async ({ page, user, browserName }) => {
  test.skip(browserName !== 'chromium', 'only Chrome can be slowed down');
  await account(user);
  const at = '2026-12-20T00:00:00.000Z'; // older, so Plan A stays on top
  for (let i = 0; i < 40; i++) {
    const c = courses.slice(i, i + 6);
    await put(`users/${user}H/timetables/x${i}`, { timetableData: {
      id: `x${i}`, name: `Backup ${i}`, createdAt: at, updatedAt: at, campus: 'hyderabad', term: '2026-2027_sem2', clashWarnings: [],
      selectedSections: c.map((x) => ({ courseCode: x.course_code, sectionId: 'L1', section: x.sections[0] })),
    } });
  }
  const slow = await page.context().newCDPSession(page);
  await slow.send('Emulation.setCPUThrottlingRate', { rate: 6 });
  const began = Date.now();
  await registration(page, user);
  const took = Math.round((Date.now() - began) / 1000);
  console.log(`Registration open after ${took} s with the processor slowed six times`);
  expect(took).toBeLessThan(60);
  await tap(page, /^Got it on ERP$/);
  await expect.poll(async () => (await marks(user)).length).toBe(1);
});
