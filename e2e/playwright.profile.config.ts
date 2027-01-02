import { defineConfig, devices } from '@playwright/test';
import compat from './playwright.compat.config';

/** Where the time goes, per page and task: see README, "Profiler". */
export default defineConfig({
  ...compat,
  testDir: './profile',
  fullyParallel: false,
  workers: Number(process.env.WORKERS ?? 1), // one at a time, or they slow each other down
  timeout: 240_000,
  reporter: [['list']],
  outputDir: './test-results/profile-tmp',
  globalSetup: './profile/seed.ts',
  use: { ...compat.use, trace: 'off', screenshot: 'off' },
  webServer: (compat.webServer as any[]).map((s) => (s.env ? { ...s, env: { WEB_ROOT: process.env.WEB_ROOT ?? '../build/web-profile' } } : s)),
  projects: [{ name: 'Chrome', use: { ...devices['Desktop Chrome'], channel: 'chromium', launchOptions: { args: ['--enable-gpu', '--use-angle=metal'] } } }],
});
