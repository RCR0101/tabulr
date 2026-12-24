import { expect, FAILED, labels, open, seen, tap, test } from './app';
import { put, student } from './seed';

/** An admin for real in the security rules; only the callable that says so is faked. */
test.beforeEach(async ({ page, user }) => {
  await student(user);
  await put(`admin_emails/${user}@hyderabad.bits-pilani.ac.in`, { role: 'admin' });
  await put('chamber_suggestions/one', {
    campus: 'goa', professorId: 'p', professorName: 'Test Person', chamber: 'B-1', submittedBy: 'x', status: 'pending', submittedAt: '2026-12-24',
  });
  await page.route(/checkAdminStatus/, (r) => r.fulfill({
    status: 200, contentType: 'application/json',
    headers: { 'Access-Control-Allow-Origin': '*', 'Access-Control-Allow-Headers': '*, authorization, content-type, x-firebase-gmpid, x-firebase-client' },
    body: JSON.stringify({ result: { isAdmin: true } }),
  }));
});

test('the dashboard lists what is waiting, and opens it', async ({ page, user }, info) => {
  await open(page, '/admin', user);
  await seen(page, /To do/);
  await seen(page, /chamber correction/);
  await page.waitForTimeout(3000);
  await info.attach('dashboard', { body: await page.screenshot(), contentType: 'image/png' });
  await page.screenshot({ path: `test-results/admin-${info.project.name}.png` });
  await tap(page, /chamber correction/);
  await seen(page, /Test Person/); // Goa's, though this admin is at Hyderabad
  await page.waitForTimeout(1500);
  await page.screenshot({ path: `test-results/admin-chambers-${info.project.name}.png` });
  expect((await labels(page)).filter((l) => FAILED.test(l))).toEqual([]);
});
