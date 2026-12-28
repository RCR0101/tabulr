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

// Phones drop the graphics connection when they run low on memory or the app is
// in the background. On Flutter 3.44 the page then stayed white until a reload.
// On 3.47 it still stays white about one time in four (a race inside Flutter), so
// this fails only when three goes in a row do.
test.describe('graphics', () => {
  test.describe.configure({ retries: 2 });

  test('comes back after the graphics connection drops', async ({ page, browser, browserName }) => {
    test.skip(browserName !== 'chromium', 'only Chromium can be told to drop it');
    await page.route(/workers\.dev\/(log|perf)$/, (r) => r.abort());
    await page.goto('/', { waitUntil: 'commit' });
    await page.locator('#loading').waitFor({ state: 'detached', timeout: 60_000 });
    await page.waitForTimeout(3000);
    // A white page compresses to almost nothing.
    const drawn = async () => (await page.screenshot()).length > 20_000;
    expect(await drawn()).toBe(true);
    await (await browser.newBrowserCDPSession()).send('Browser.crashGpuProcess').catch(() => {});
    await page.waitForTimeout(2000);
    await expect.poll(async () => {
      await page.mouse.move(100 + Math.random() * 900, 100 + Math.random() * 500, { steps: 15 }); // hovering redraws
      return drawn();
    }, { timeout: 20_000 }).toBe(true);
  });
});

test('shared URLs have distinct cards before Flutter starts', async ({ request }) => {
  for (const [path, artwork] of [
    ['/', 'home'], ['/profile', 'profile'], ['/cgpa', 'cgpa'],
    ['/acad-drives/CS%20F111', 'acad-drives'], ['/s/demo', 'shared'],
  ]) {
    const response = await request.get(path);
    expect(response.ok()).toBeTruthy();
    const body = await response.text();
    expect(body).toContain('flutter_bootstrap.js');
    expect(body).toContain(`property="og:image" content="https://tabulr.net/previews/${artwork}.png"`);
    if (artwork === 'shared') expect(body).not.toContain('/s/demo');
    const image = await request.get(`/previews/${artwork}.png`);
    expect(image.headers()['content-type']).toContain('image/png');
  }
});
