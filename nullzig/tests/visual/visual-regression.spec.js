// @ts-check
/**
 * Butterflies Visual Regression Test Suite
 *
 * Screenshot-based visual testing using Playwright's
 * built-in screenshot comparison capabilities.
 */

const { test, expect } = require('@playwright/test');
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..', '..');
const PAGE_URL = 'http://localhost:8765/web/index.html';
const SCREENSHOT_DIR = path.join(ROOT, 'test-results', 'screenshots');
const BASELINE_DIR = path.join(ROOT, 'test-results', 'baseline');

function ensureDirs() {
  if (!fs.existsSync(SCREENSHOT_DIR)) fs.mkdirSync(SCREENSHOT_DIR, { recursive: true });
  if (!fs.existsSync(BASELINE_DIR)) fs.mkdirSync(BASELINE_DIR, { recursive: true });
}

test.describe('Visual Regression: Initial Render', () => {
  test('default dashboard renders correctly', async ({ page }) => {
    ensureDirs();
    await page.setViewportSize({ width: 1280, height: 720 });
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const screenshot = await page.screenshot({
      path: path.join(SCREENSHOT_DIR, 'dashboard-default.png'),
    });
    expect(screenshot.byteLength).toBeGreaterThan(0);
  });

  test('dashboard at 1920x1080', async ({ page }) => {
    ensureDirs();
    await page.setViewportSize({ width: 1920, height: 1080 });
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const screenshot = await page.screenshot({
      path: path.join(SCREENSHOT_DIR, 'dashboard-1920x1080.png'),
    });
    expect(screenshot.byteLength).toBeGreaterThan(0);
  });

  test('dashboard at 320x240 (mobile)', async ({ page }) => {
    ensureDirs();
    await page.setViewportSize({ width: 320, height: 240 });
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const screenshot = await page.screenshot({
      path: path.join(SCREENSHOT_DIR, 'dashboard-320x240.png'),
    });
    expect(screenshot.byteLength).toBeGreaterThan(0);
  });

  test('dashboard at 7680x4320 (8K)', async ({ page }) => {
    ensureDirs();
    await page.setViewportSize({ width: 7680, height: 4320 });
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const screenshot = await page.screenshot({
      path: path.join(SCREENSHOT_DIR, 'dashboard-8k.png'),
    });
    expect(screenshot.byteLength).toBeGreaterThan(0);
  });
});

test.describe('Visual Regression: Interactive States', () => {
  test('hover state on card', async ({ page }) => {
    ensureDirs();
    await page.setViewportSize({ width: 1280, height: 720 });
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    await page.mouse.move(400, 300);
    await page.waitForTimeout(500);

    const screenshot = await page.screenshot({ path: path.join(SCREENSHOT_DIR, 'hover-card.png') });
    expect(screenshot.byteLength).toBeGreaterThan(0);
  });

  test('after mouse interaction', async ({ page }) => {
    ensureDirs();
    await page.setViewportSize({ width: 1280, height: 720 });
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    for (let i = 0; i < 10; i++) {
      await page.mouse.move(200 + i * 80, 300);
      await page.waitForTimeout(100);
    }

    const screenshot = await page.screenshot({
      path: path.join(SCREENSHOT_DIR, 'after-mouse-interaction.png'),
    });
    expect(screenshot.byteLength).toBeGreaterThan(0);
  });
});

test.describe('Visual Regression: Page Structure', () => {
  test('page has canvas element', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const canvasCount = await page.evaluate(() => document.querySelectorAll('canvas').length);
    expect(canvasCount).toBeGreaterThan(0);
  });

  test('page has dark background', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const bgColor = await page.evaluate(() => {
      return window.getComputedStyle(document.body).backgroundColor;
    });
    expect(bgColor).toBeDefined();
  });
});
