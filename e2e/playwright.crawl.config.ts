import { defineConfig, devices } from '@playwright/test';
import compat from './playwright.compat.config';

/** Presses every button on every page, looking for bugs: see README, "Crawler". */
export default defineConfig({
  ...compat,
  testDir: './crawl',
  timeout: 300_000,
  retries: 0,
  reporter: [['list']],
  outputDir: './test-results/crawl',
  globalSetup: './profile/seed.ts',
  use: { ...compat.use, trace: 'off', screenshot: 'off' },
  projects: process.env.WEB_ROOT
    // A debug build says when something doesn't fit; the real one never does. So, the sizes things don't fit in.
    ? [
      { name: 'Laptop', use: { ...devices['Desktop Chrome'], viewport: { width: 1280, height: 600 } } },
      { name: 'Android', use: { ...devices['Pixel 7'], viewport: { width: 360, height: 640 } } },
      { name: 'Sideways', use: { ...devices['Pixel 7 landscape'], viewport: { width: 740, height: 360 } } },
      { name: 'Typing', use: { ...devices['Pixel 7'], viewport: { width: 360, height: 380 } } }, // what a keyboard leaves
    ]
    : [{ name: 'Chrome', use: devices['Desktop Chrome'] }, { name: 'Android', use: devices['Pixel 7'] }],
});
