import { defineConfig, devices } from '@playwright/test';
import compat from './playwright.compat.config';

/** The app when everyone uses it at once: see README, "Stress". Local emulators only. */
export default defineConfig({
  ...compat,
  testDir: './stress',
  fullyParallel: false,
  workers: 1, // each test is a crowd by itself
  timeout: 600_000,
  expect: { timeout: 60_000 },
  reporter: [['list']],
  outputDir: './test-results/stress',
  globalSetup: './profile/seed.ts', // a campus of real size
  projects: [
    { name: 'Chrome', use: devices['Desktop Chrome'] },
    { name: 'Android', use: devices['Pixel 7'] },
  ],
});
