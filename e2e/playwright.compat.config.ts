import { defineConfig, devices } from '@playwright/test';

/**
 * Real student tasks in every browser, on a build pointed at local Firebase
 * emulators (see README, "Compatibility suite"). Never touches live data.
 */
const PORT = 8190;
const inApp = {
  whatsapp: 'Mozilla/5.0 (Linux; Android 14; Pixel 7 Build/UQ1A; wv) AppleWebKit/537.36 (KHTML, like Gecko) Version/4.0 Chrome/131.0.0.0 Mobile Safari/537.36 WhatsApp/2.24',
  instagram: 'Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Instagram 330.0.0.0',
};

export default defineConfig({
  testDir: './compat',
  timeout: 150_000,
  expect: { timeout: 15_000 },
  fullyParallel: true,
  workers: Number(process.env.WORKERS ?? 3),
  reporter: [['list'], ['./compat/table-reporter.ts']],
  outputDir: './test-results/compat',
  globalSetup: './compat/seed.ts',
  // Where students are. CI machines are on UTC, five and a half hours behind.
  use: { timezoneId: 'Asia/Kolkata', baseURL: `http://127.0.0.1:${PORT}`, screenshot: 'only-on-failure', trace: 'retain-on-failure' },
  webServer: [
    { command: `node serve.mjs ${PORT}`, env: { WEB_ROOT: process.env.WEB_ROOT ?? '../build/web-e2e' }, port: PORT, reuseExistingServer: false },
    { command: 'cp ../firestore.rules compat/ && exec firebase emulators:start --config compat/firebase.json --project demo-tabulr --only auth,firestore', port: 8181, reuseExistingServer: false, timeout: 60_000, gracefulShutdown: { signal: 'SIGTERM', timeout: 10_000 } },
  ],
  projects: [
    { name: 'Chrome', use: devices['Desktop Chrome'] },
    { name: 'Edge', use: devices['Desktop Edge'] },
    { name: 'Firefox', use: devices['Desktop Firefox'] },
    { name: 'Safari', use: devices['Desktop Safari'] },
    { name: 'Android', use: devices['Pixel 7'] },
    { name: 'iPhone', use: devices['iPhone 14'] },
    { name: 'iPad', use: devices['iPad (gen 7)'] },
    { name: 'WhatsApp', use: { ...devices['Pixel 7'], userAgent: inApp.whatsapp } },
    { name: 'Instagram', use: { ...devices['iPhone 14'], userAgent: inApp.instagram } },
  ],
});
