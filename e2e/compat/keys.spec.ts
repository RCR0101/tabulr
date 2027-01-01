import type { Page } from '@playwright/test';
import { expect, labels, middle, open, seen, tap, test } from './app';
import { student } from './seed';

/** The timetable editor with a keyboard and a mouse, and lists on a tablet. */

const gone = (page: Page, what: RegExp) =>
  expect.poll(async () => (await labels(page)).some((l) => what.test(l)), { timeout: 15_000 }).toBe(false);

async function editor(page: Page, user: string) {
  await open(page, '/timetables/t1', user);
  await seen(page, /^Registration$/);
  await page.waitForTimeout(6500); // "Course data was updated" has come and gone
}

test.describe('on a computer', () => {
  test.beforeEach(async ({ user, isMobile }) => {
    test.skip(isMobile, 'for a mouse and a keyboard');
    await student(user, { currentSections: true });
  });

  test('keys walk the week, open a class, remove it and bring it back', async ({ page, user }) => {
    await editor(page, user);
    for (let i = 0; i < 6; i++) await page.keyboard.press('ArrowLeft');
    await page.keyboard.press('Enter'); // CS F212 is Monday's only class
    await seen(page, /^Close details/);
    await seen(page, /^L2 · /);
    await page.keyboard.press('Escape');
    await gone(page, /^L2 · /);
    await page.keyboard.press('o');
    await seen(page, /^Switch to L2/);
    await page.keyboard.press('Escape');
    await gone(page, /^Switch to L2/);
    await page.keyboard.press('Delete');
    await gone(page, /^CS F212 L1, /);
    await page.keyboard.press('ControlOrMeta+z');
    await seen(page, /^CS F212 L1, /);

    await page.keyboard.press('/');
    await page.waitForTimeout(400);
    await page.keyboard.type('dsa?3', { delay: 60 });
    await page.waitForTimeout(800);
    await gone(page, /^Keyboard shortcuts$/);
    await seen(page, /^CS F212 L1, /);
  });

  test('the course filters open and close, and clicking a class twice unselects it', async ({ page, user }) => {
    await editor(page, user);
    await tap(page, /^Filters$/);
    await seen(page, /^Show \d+ courses$/);
    // Held down across two days at 9 AM: CS F211 can't be taken without one.
    const [x1, y] = await middle(page, /^Monday 9 AM$/), [x2] = await middle(page, /^Saturday 9 AM$/);
    await page.mouse.move(x1, y); await page.mouse.down(); await page.mouse.move(x2, y, { steps: 8 }); await page.mouse.up();
    await seen(page, /^Show \d+ courses?$/);
    await tap(page, /^Show \d+ courses?$/);
    await seen(page, /^6 hours off$/);
    await tap(page, /^Remove 6 hours off$/);
    await gone(page, /^6 hours off$/);
    await tap(page, /^CS F212 L1, /);
    await seen(page, /^Close details/);
    await page.waitForTimeout(600);
    await tap(page, /^CS F212 L1, /);
    await gone(page, /^Close details/);
  });

  test('? lists the keys, and 3 shows the agenda', async ({ page, user }) => {
    await editor(page, user);
    await page.keyboard.press('Shift+?');
    await seen(page, /Keyboard shortcuts/);
    await page.keyboard.press('Escape');
    await gone(page, /Keyboard shortcuts/);
    await page.keyboard.press('3');
    await seen(page, /^Monday/);
    await page.keyboard.press('2');
    await seen(page, /^CS F212 L1, /);
  });

  test('right-click opens our menu on a class, and the browser\'s everywhere else', async ({ page, user }) => {
    await editor(page, user);
    await page.evaluate(() => {
      (window as any).ours = [];
      window.addEventListener('contextmenu', (e) => (window as any).ours.push(e.defaultPrevented));
    });
    const [x, y] = await middle(page, /^CS F212 L1, /);
    await page.mouse.move(x - 4, y);
    await page.mouse.move(x, y);
    await page.waitForTimeout(300);
    await page.mouse.click(x, y, { button: 'right', delay: 40 });
    await seen(page, /^Past papers$/);
    await tap(page, /^Other sections$/);
    await seen(page, /^Switch to L2/);
    await page.keyboard.press('Escape');

    await page.mouse.move(5, 5);
    await page.waitForTimeout(300);
    await page.mouse.click(5, 5, { button: 'right', delay: 40 });
    await expect.poll(() => page.evaluate(() => (window as any).ours)).toEqual([true, false]);

    // The pointer never leaves a class that is removed under it.
    await page.keyboard.press('Escape');
    await page.mouse.move(x - 4, y);
    await page.mouse.move(x, y);
    await page.waitForTimeout(300);
    await page.mouse.click(x, y, { button: 'right', delay: 40 });
    await tap(page, /^Remove section$/);
    await gone(page, /^CS F212 L1, /);
    await page.waitForTimeout(300);
    await page.mouse.click(5, 5, { button: 'right', delay: 40 });
    await expect.poll(() => page.evaluate(() => (window as any).ours.at(-1))).toBe(false);
  });
});

test('a tablet shows a course beside the list', async ({ page, user }, info) => {
  test.skip(info.project.name !== 'iPad', 'for tablets');
  await student(user, { currentSections: true });
  await open(page, '/catalog', user);
  await tap(page, /^CS F212/);
  await seen(page, /^Close( Close)?$/);
  await seen(page, /^CS F211/); // the list is still there
  await tap(page, /^Close( Close)?$/);
  await gone(page, /^Close( Close)?$/);
});
