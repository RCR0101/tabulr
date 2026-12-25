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
  projects: [{ name: 'Chrome', use: devices['Desktop Chrome'] }, { name: 'Android', use: devices['Pixel 7'] }],
});
