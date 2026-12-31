import { test, expect } from '@playwright/test';

// Exercise only local assets. No sign-in, real student data or external calls.
test('screenshot reader recognises synthetic rows entirely on device', async ({ page, baseURL }) => {
  const outside: string[] = [];
  await page.route('**/*', route => {
    const url = new URL(route.request().url());
    if (url.origin === new URL(baseURL!).origin) return route.continue();
    outside.push(url.origin);
    return route.abort();
  });
  await page.goto('/robots.txt');
  await page.addScriptTag({url:'/read-week.js'});
  const result = await page.evaluate(async () => {
    const canvas = document.createElement('canvas');
    canvas.width = 720;
    canvas.height = 220;
    const ctx = canvas.getContext('2d')!;
    ctx.fillStyle = 'white';
    ctx.fillRect(0,0,720,220);
    ctx.fillStyle = 'black';
    ctx.font = '44px Arial';
    ctx.fillText('CS F211 L2', 60, 75);
    ctx.fillText('MATH F111 T3',60,163);
    const blob = await new Promise<Blob>(resolve => canvas.toBlob(b => resolve(b!)));
    const reader = (window as unknown as {tabulrReadWeek(bytes: Uint8Array): Promise<string>});
    return reader.tabulrReadWeek(new Uint8Array(await blob.arrayBuffer()));
  });
  expect(result).toMatch(/CS\s*F211\s*L2/);
  expect(result).toMatch(/MATH\s*F111\s*T3/);
  expect(outside).toEqual([]);
});

test('an opted-in offline copy is rendered as text and can be erased', async ({ page, browserName }) => {
  test.skip(browserName !== 'chromium', 'Offline emulation varies by browser');
  await page.goto('/robots.txt');
  await page.evaluate(async () => {
    localStorage.setItem('tabulr.offline.week.v1', JSON.stringify({
      name: '<b>My plan</b>', campus: 'Pilani', at: new Date(),
      days: { M: ['CS F211 · L2'] },
    }));
    await navigator.serviceWorker.register('/offline.js');
    await navigator.serviceWorker.ready;
  });
  await page.reload();
  await page.context().setOffline(true);
  await page.goto('/calendar', {waitUntil:'commit'});
  await expect(page.getByText('CS F211 · L2')).toBeVisible();
  await expect(page.locator('#week b')).toHaveCount(0);
  page.once('dialog', dialog => dialog.dismiss());
  await page.getByText('Forget offline copy').click();
  await expect(page.getByText('Forget offline copy')).toBeVisible();
  page.once('dialog', dialog => dialog.accept());
  await page.getByText('Forget offline copy').click();
  await expect(page.locator('#week')).toBeHidden();
  expect(await page.evaluate(() => localStorage.getItem('tabulr.offline.week.v1'))).toBeNull();
});
