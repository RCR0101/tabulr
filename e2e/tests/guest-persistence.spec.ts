import { test, expect, Page } from '@playwright/test';
import { waitForFirstFrame } from './_helpers';

/**
 * A guest's timetable must still be there on their next visit.
 *
 * It wasn't: the guest editor loaded from the retired `user_timetable_data`
 * key, so every visit opened a new empty "My Timetable" and the saved one sat
 * unlisted in localStorage. Only a real browser shows this, because the
 * failure is in which storage key a reload reads.
 *
 *   flutter build web --wasm && python3 e2e/serve.py
 *   npx playwright test guest-persistence --project=chromium
 */

const LIST_KEY = 'flutter.user_timetables_list';

/** Ids of every guest timetable stored, listed or not. */
const storedIds = (page: Page) =>
  page.evaluate(() =>
    Object.keys(localStorage)
      .filter((k) => /^flutter\.timetable_\d+$/.test(k))
      .map((k) => k.slice('flutter.timetable_'.length))
      .sort(),
  );

const listedIds = (page: Page) =>
  page.evaluate((k) => JSON.parse(localStorage.getItem(k) ?? '[]') as string[], LIST_KEY);

/** What each semantics node says: its aria-label, or a leaf's text (buttons). */
const labels = (page: Page) =>
  page.evaluate(() =>
    Array.from(document.querySelectorAll('flt-semantics'))
      .map((e) => e.getAttribute('aria-label') ?? (e.childElementCount ? '' : e.textContent ?? ''))
      .map((l) => l.trim())
      .filter(Boolean),
  );

/**
 * Clicks the semantics node labelled [label] where it sits on screen. The
 * flutter-view intercepts pointer events, so the node itself can't be clicked.
 */
async function tap(page: Page, label: string) {
  const box = await page.evaluate((l) => {
    const nodes = Array.from(document.querySelectorAll('flt-semantics')).filter(
      (e) => (e.getAttribute('aria-label') ?? e.textContent ?? '').trim() === l,
    );
    const r = nodes.at(-1)?.getBoundingClientRect();
    return r ? { x: r.x + r.width / 2, y: r.y + r.height / 2 } : null;
  }, label);
  expect(box, `no "${label}" on screen`).not.toBeNull();
  await page.mouse.click(box!.x, box!.y);
}

async function enterAsGuest(page: Page) {
  await page.goto('/', { waitUntil: 'commit' });
  await waitForFirstFrame(page);
  await page.evaluate(() =>
    (document.querySelector('flt-semantics-placeholder') as HTMLElement | null)?.click(),
  );
  await expect.poll(() => labels(page)).toContain('Continue as Guest');
  await tap(page, 'Continue as Guest');
  await expect.poll(() => storedIds(page)).not.toEqual([]);
}

test('a guest reopens the same timetable after a reload', async ({ page }) => {
  await enterAsGuest(page);

  const ids = await storedIds(page);
  expect(ids).toHaveLength(1);
  expect(await listedIds(page), 'the first timetable must be listed').toEqual(ids);

  await page.reload({ waitUntil: 'commit' });
  await enterAsGuest(page);

  // The old load path read a retired key, found nothing and started a fresh
  // timetable, so a second id appeared and the first was never shown again.
  expect(await storedIds(page), 'reload must reopen the same timetable').toEqual(ids);
});

test('the empty-timetable card opens the compulsory-course loader', async ({ page }) => {
  await enterAsGuest(page);
  await expect.poll(() => labels(page)).toContain('Add my compulsory courses');

  await tap(page, 'Add my compulsory courses');

  // The dialog's title isn't in the semantics tree; its branch picker is.
  await expect.poll(() => labels(page)).toContain('Select your branch');
});
