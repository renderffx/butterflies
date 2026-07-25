// @ts-check
const { defineConfig } = require('@playwright/test');

module.exports = defineConfig({
  testDir: './tests',
  timeout: 120000,
  retries: process.env.CI ? 3 : 1,
  workers: process.env.CI ? 1 : 2,
  fullyParallel: false,
  forbidOnly: !!process.env.CI,
  expect: {
    timeout: 10000,
  },
  use: {
    headless: true,
    viewport: { width: 1280, height: 720 },
    actionTimeout: 15000,
    navigationTimeout: 20000,
    screenshot: 'only-on-failure',
    trace: 'on-first-retry',
    video: 'retain-on-failure',
  },
  projects: [
    {
      name: 'chromium',
      use: { browserName: 'chromium' },
    },
    {
      name: 'firefox',
      use: { browserName: 'firefox' },
    },
    {
      name: 'webkit',
      use: { browserName: 'webkit' },
    },
    {
      name: 'mobile-chrome',
      use: {
        browserName: 'chromium',
        viewport: { width: 375, height: 812 },
        isMobile: true,
        hasTouch: true,
        userAgent: 'Mozilla/5.0 (iPhone; CPU iPhone OS 15_0 like Mac OS X) Butterflies/1.0',
      },
    },
    {
      name: 'desktop-edge',
      use: {
        browserName: 'chromium',
        viewport: { width: 1920, height: 1080 },
        channel: 'msedge',
      },
    },
  ],
  webServer: {
    command: 'bunx http-server . -p 8765 -s --cors -c-1',
    port: 8765,
    reuseExistingServer: true,
    timeout: 20000,
  },
  reporter: process.env.CI
    ? [
        ['html', { open: 'never' }],
        ['github'],
        ['json', { outputFile: 'test-results/test-results.json' }],
      ]
    : [['list'], ['json', { outputFile: 'test-results/test-results.json' }]],
});
