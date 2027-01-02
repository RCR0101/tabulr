import { expect } from '@playwright/test';
import { open, test } from './app';
import { student } from './seed';

// Course file lists were kept for ever, so a few big courses filled the browser
// and nothing else could be saved. Starting the app makes room.
test('a browser full of old course file lists gets its room back', async ({ page, user }) => {
  await student(user);
  await page.goto('/version.json');
  const before = await page.evaluate(() => {
    // As the app saves them, oldest first. One has a dash, which Safari counts double.
    const copy = (n: number, size: number) => JSON.stringify(JSON.stringify({ cachedAt: `2026-12-0${n}T10:00:00.000`, data: [{ code: `X${n}`, pad: (n === 2 ? '–' : '') + 'x'.repeat(size) }] }));
    for (const n of [1, 2, 3, 4]) localStorage.setItem(`flutter.fs_cache_acad_shard_X${n}`, copy(n, n === 2 ? 500_000 : 900_000));
    localStorage.setItem('flutter.keep_me', '"mine"');
    return Object.keys(localStorage).filter((k) => k.includes('acad_shard')).length;
  });
  expect(before).toBe(4);
  await open(page, '/timetables', user);
  await expect.poll(() => page.evaluate(() => Object.keys(localStorage).filter((k) => k.includes('acad_shard')))).toEqual(['flutter.fs_cache_acad_shard_X4']);
  expect(await page.evaluate(() => localStorage.getItem('flutter.keep_me'))).toBe('"mine"');
});
