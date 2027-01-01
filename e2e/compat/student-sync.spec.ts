import { devices, type Page } from '@playwright/test';
import { expect, fence, open, seen, tap, test } from './app';
import { list, student } from './seed';

async function registration(page: Page, user: string) {
  await open(page, '/timetables', user);
  await tap(page, /^Plan A/);
  await tap(page, /^(Register|Registration)$/);
  await seen(page, /Progress · Synced/);
}

async function signOut(page: Page) {
  await tap(page, /^Back( Back)?$/);
  await tap(page, /^Search actions/);
  await seen(page, /Try .free thu|^Navigate|^Week preferences|^All\b|^Saved plans/i);
  await page.keyboard.type('sign out');
  await seen(page, /^Sign out/);
  await page.keyboard.press('Enter');
  await seen(page, /Continue as Guest/i);
}

async function marks(id: string) {
  const docs = await list(`users/${id}H/student_plans`);
  const key = Buffer.from('hyderabad.registration.2026-2027_sem2.t1').toString('base64url');
  const doc = docs.find(d => d.name.split('/').pop().replace(/=+$/, '') === key);
  const rows = doc?.fields.rows.arrayValue.values ?? [];
  return rows.map((v: { stringValue: string }) => v.stringValue).sort();
}

test('registration merges offline phone edits and keeps accounts separate', async ({ browser, page, user }, info) => {
  test.skip(info.project.name !== 'Chrome', 'One paired desktop and phone run per build');
  const other = user.replace('f2023', 'f2024');
  await Promise.all([student(user, { currentSections: true }), student(other, { currentSections: true })]);
  const phone = await browser.newContext({ ...devices['Pixel 7'], baseURL: info.project.use.baseURL });
  const errors: string[] = [];
  phone.on('weberror', e => errors.push(String(e.error())));
  try {
    await fence(phone);
    await phone.addInitScript(() => Object.defineProperty(navigator, 'platform', { get: () => 'Linux armv8l' }));
    const mobile = await phone.newPage();
    await Promise.all([registration(page, user), registration(mobile, user)]);
    await phone.setOffline(true);
    await mobile.keyboard.press('ArrowDown');
    await mobile.keyboard.press('s');
    await seen(mobile, /won.t move this/);
    await page.keyboard.press('ArrowUp');
    await page.keyboard.press('f');
    await seen(page, /Marked full/);
    await expect.poll(() => marks(user)).toEqual(['-CS F212 L1']);
    await phone.setOffline(false);
    await expect.poll(() => marks(user), { timeout: 35000 }).toEqual(['+CS F211 L1', '-CS F212 L1']);
    await Promise.all([seen(page, /won.t move this/), seen(mobile, /Marked full/)]);
    // Use the same phone profile and Tabulr storage for all three sign-ins.
    await signOut(mobile);
    await mobile.close();
    const switched = await phone.newPage();
    await registration(switched, other);
    await seen(switched, /Remaining \(2\)/);
    expect(await marks(other)).toEqual([]);
    await signOut(switched);
    await switched.close();
    const restored = await phone.newPage();
    await registration(restored, user);
    await seen(restored, /won.t move this/);
    await seen(restored, /Marked full/);
    // Reopen the two rows concurrently on different devices. Neither
    // transaction may bring the other device's cleared mark back.
    await restored.keyboard.press('ArrowDown');
    await Promise.all([restored.keyboard.press('r'), page.keyboard.press('r')]);
    await expect.poll(() => marks(user)).toEqual([]);
    await Promise.all([seen(page, /Remaining \(2\)/), seen(restored, /Remaining \(2\)/)]);
    expect(await marks(other)).toEqual([]);
    expect(errors, 'uncaught errors on the phone').toEqual([]);
  } finally {
    await phone.close();
  }
});
