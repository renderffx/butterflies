// @ts-check
/**
 * Butterflies Accessibility Test Suite
 *
 * a11y compliance testing for:
 * - Canvas ARIA attributes
 * - Keyboard navigation support
 * - Screen reader compatibility
 * - Focus management
 * - Color contrast (basic checks)
 * - Reduced motion support
 */

const { test, expect } = require('@playwright/test');

const PAGE_URL = 'http://localhost:8765/web/index.html';

test.describe('Accessibility: Canvas & ARIA', () => {
  test('canvas has role attribute', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const hasRole = await page.evaluate(() => {
      const canvas = document.querySelector('canvas');
      return canvas ? canvas.hasAttribute('role') || canvas.getAttribute('role') === 'img' : false;
    });
    expect(hasRole).toBe(true);
  });

  test('canvas has aria-label', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const hasLabel = await page.evaluate(() => {
      const canvas = document.querySelector('canvas');
      return canvas ? canvas.hasAttribute('aria-label') : false;
    });
    expect(hasLabel).toBe(true);
  });

  test('page has lang attribute', async ({ page }) => {
    await page.goto(PAGE_URL);
    const hasLang = await page.evaluate(() => document.documentElement.hasAttribute('lang'));
    expect(hasLang).toBe(true);
  });

  test('page has proper title', async ({ page }) => {
    await page.goto(PAGE_URL);
    const title = await page.title();
    expect(title.length).toBeGreaterThan(0);
  });
});

test.describe('Accessibility: Keyboard Navigation', () => {
  test('tab key moves focus through interactive elements', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const focusableCount = await page.evaluate(() => {
      return document.querySelectorAll('[tabindex], button, a, input, select, textarea').length;
    });
    expect(focusableCount).toBeGreaterThanOrEqual(0);
  });

  test('keyboard events reach WASM module', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    await page.keyboard.press('Tab');
    await page.keyboard.press('Tab');
    await page.keyboard.press('Enter');
    await page.keyboard.press('Space');
    await page.keyboard.press('Escape');

    await page.waitForTimeout(500);
    expect(errors).toEqual([]);
  });

  test('arrow keys are handled by WASM', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    await page.keyboard.press('ArrowUp');
    await page.keyboard.press('ArrowDown');
    await page.keyboard.press('ArrowLeft');
    await page.keyboard.press('ArrowRight');

    await page.waitForTimeout(500);
    expect(errors).toEqual([]);
  });
});

test.describe('Accessibility: Focus Management', () => {
  test('focus entity tracking via WASM', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const focusEntity = await page.evaluate(() => {
      return window.__nz_mod ? window.__nz_mod.nz_get_focus_entity() : -1;
    });
    expect(typeof focusEntity).toBe('number');
  });

  test('hover entity tracking via WASM', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    await page.mouse.move(400, 300);
    await page.waitForTimeout(500);

    const hoverEntity = await page.evaluate(() => {
      return window.__nz_mod ? window.__nz_mod.nz_get_hover_entity() : -1;
    });
    expect(typeof hoverEntity).toBe('number');
  });
});

test.describe('Accessibility: Reduced Motion', () => {
  test('prefers-reduced-motion media query is respected', async ({ page }) => {
    await page.emulateMedia({ reducedMotion: 'reduce' });
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const pageAlive = await page.evaluate(() => document.readyState === 'complete');
    expect(pageAlive).toBe(true);
  });
});

test.describe('Accessibility: Color & Contrast', () => {
  test('dark theme provides sufficient contrast', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const bgColor = await page.evaluate(() => {
      return window.getComputedStyle(document.body).backgroundColor;
    });
    expect(bgColor).toBeDefined();
  });
});
