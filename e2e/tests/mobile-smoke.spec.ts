import { devices, expect, test } from '@playwright/test';

// One additional cold start per phone engine. No emulator, login or extra build.
for (const [engine, phone] of [['chromium', 'Pixel 7'], ['webkit', 'iPhone 14']] as const) {
  test.describe(phone, () => {
    const { viewport, userAgent, deviceScaleFactor, hasTouch, isMobile } = devices[phone];
    test.use({ viewport, userAgent, deviceScaleFactor, hasTouch, isMobile });
    test('mobile entry survives rotation', async ({ browserName, page }) => {
      test.skip(browserName !== engine);
      const errors: string[] = [];
      page.on('pageerror', e => errors.push(String(e)));
      await page.route(/workers\.dev\/(log|perf)$/, r => r.abort());
      await page.goto('/', { waitUntil: 'commit' });
      await page.locator('#loading').waitFor({ state: 'detached' });
      await expect.poll(() => page.evaluate(() => {
        (document.querySelector('flt-semantics-placeholder') as HTMLElement | null)?.click();
        return document.querySelector('flt-semantics-host')?.textContent ?? '';
      })).toContain('Continue as Guest');
      const guest = page.getByRole('button', { name: /Continue as Guest/ }).first();
      await expect(guest).toBeInViewport();
      await page.setViewportSize({ width: viewport.height, height: viewport.width });
      await expect.poll(() => page.evaluate(() => innerWidth > innerHeight &&
        document.documentElement.scrollWidth <= innerWidth + 1)).toBe(true);
      await page.setViewportSize(viewport);
      await expect(guest).toBeInViewport();
      await guest.tap({ trial: true });
      expect(errors).toEqual([]);
    });
  });
}
