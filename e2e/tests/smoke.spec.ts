import { readFileSync } from 'node:fs';
import { expect, test } from '@playwright/test';

/**
 * The real release build: does it start, on the right version, without a crash?
 * CI runs it before a release, and Deploy Production runs it on tabulr.net,
 * where a failure puts the previous version back.
 */
for (const path of ['/', '/catalog', '/faq']) {
  test(`starts at ${path}`, async ({ page }) => {
    const crashes: string[] = [];
    page.on('pageerror', (e) => crashes.push(String(e)));
    page.on('console', (m) => {
      if (/LateInit|has not been init|Null check|RangeError|TypeError|Assertion|Bad state|Concurrent mod/.test(m.text())) crashes.push(m.text().slice(0, 400));
    });
    // Test visits stay out of the crash counts.
    await page.route(/workers\.dev\/(log|perf)$/, (r) => r.abort());

    await page.goto(path, { waitUntil: 'commit' });
    await page.locator('#loading').waitFor({ state: 'detached', timeout: 60_000 });
    await expect.poll(() => page.evaluate(() => {
      (document.querySelector('flt-semantics-placeholder') as HTMLElement | null)?.click();
      return document.querySelector('flt-semantics-host')?.textContent ?? '';
    })).toMatch(/Continue as Guest/);
    await page.waitForTimeout(3000);
    expect(crashes).toEqual([]);

    const file = process.env.EXPECT_VERSION_FILE;
    if (file) {
      const live = await page.evaluate(async () => (await (await fetch('/version.json', { cache: 'no-store' })).json()).version);
      expect(live).toBe(JSON.parse(readFileSync(file, 'utf8')).version);
    }
  });
}
