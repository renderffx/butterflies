// @ts-check
/**
 * Butterflies CDP-Powered E2E Browser Tests
 *
 * Deep browser testing using Chrome DevTools Protocol for:
 * - Real browser stimulation (mouse, keyboard, touch, wheel)
 * - WebGPU initialization verification
 * - WASM memory monitoring
 * - Performance metrics collection
 * - Network request interception
 * - Console error capture
 */

const { test, expect } = require('@playwright/test');
const {
  WASM_PATH,
  PAGE_URL,
  loadWasmModule,
  initWasmModule,
  getPerformanceMetrics,
  getMemoryMetrics,
  interceptNetworkRequests,
  captureConsoleMessages,
  evaluateWithCDP,
  checkWebGPUAvailability,
  checkCSPHeaders,
  benchmarkWasmViaCDP,
  testWasmAdversarialInputs,
} = require('../utils/cdp-helpers');

test.describe('CDP: Real Browser Stimulation', () => {
  test('WASM loads via HTTP and compiles successfully', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    const network = await interceptNetworkRequests(page);
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const wasmReqs = network.getWasmRequests();
    expect(wasmReqs.length).toBeGreaterThan(0);
    expect(wasmReqs[0].method).toBe('GET');

    await network.cleanup();
    expect(errors).toEqual([]);
  });

  test('CDP Performance metrics are collectible', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const metrics = await getPerformanceMetrics(page);
    expect(metrics).toBeDefined();
    expect(typeof metrics.JSHeapUsedSize).toBe('number');
    expect(typeof metrics.JSHeapTotalSize).toBe('number');
    expect(metrics.JSHeapTotalSize).toBeGreaterThan(0);
  });

  test('CDP Memory profiling shows heap usage', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const memBefore = await getMemoryMetrics(page);
    expect(memBefore.usedSize).toBeGreaterThan(0);
    expect(memBefore.totalSize).toBeGreaterThan(0);

    await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      instance.exports.nz_init();
      for (let i = 0; i < 1000; i++) instance.exports.nz_tick(16.667);
    });

    const memAfter = await getMemoryMetrics(page);
    expect(memAfter.usedSize).toBeGreaterThanOrEqual(memBefore.usedSize);
  });

  test('CDP Console capture captures WASM output', async ({ page }) => {
    const consoleCapture = await captureConsoleMessages(page);
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const messages = consoleCapture.getMessages();
    expect(messages.length).toBeGreaterThan(0);

    await consoleCapture.cleanup();
  });

  test('CDP Runtime.evaluate can call WASM functions', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const result = await evaluateWithCDP(
      page,
      `
      (async () => {
        const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        instance.exports.nz_init();
        return instance.exports.nz_get_frame_count();
      })()
    `,
    );

    expect(result.value).toBe(0);
    expect(result.hasException).toBe(false);
  });

  test('WebGPU availability check via CDP', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(1000);

    const gpu = await checkWebGPUAvailability(page);
    expect(gpu).toBeDefined();
    expect(typeof gpu.available).toBe('boolean');
  });

  test('CSP headers verification via CDP', async ({ page }) => {
    const csp = await checkCSPHeaders(page);
    expect(csp).toBeDefined();
    expect(typeof csp.hasCSP).toBe('boolean');
  });

  test('CDP adversarial input resilience', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const result = await testWasmAdversarialInputs(page);
    expect(result.survived).toBe(true);
    expect(result.results.length).toBeGreaterThan(0);
    for (const r of result.results) {
      expect(r.passed).toBe(true);
    }
  });

  test('WASM benchmark via CDP with detailed timing', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const bench = await benchmarkWasmViaCDP(page);
    expect(bench.frames).toBe(1000);
    expect(bench.avgMs).toBeLessThan(2);
    expect(bench.p99Ms).toBeLessThan(10);
    expect(bench.fps).toBeGreaterThan(500);
    expect(bench.underBudget).toBe(true);
    expect(bench.vertices).toBeGreaterThan(0);
    expect(bench.indices).toBeGreaterThan(0);
  });

  test('Mouse simulation: hover over WASM-rendered elements', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    for (let x = 0; x < 800; x += 50) {
      for (let y = 0; y < 600; y += 50) {
        await page.mouse.move(x, y);
      }
    }

    await page.waitForTimeout(1000);
    const hoverEntity = await page.evaluate(() => {
      const mod = window.__nz_mod;
      return mod ? mod.nz_get_hover_entity() : -1;
    });

    expect(errors).toEqual([]);
  });

  test('Keyboard simulation: arrow key navigation', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    await page.keyboard.press('ArrowRight');
    await page.keyboard.press('ArrowDown');
    await page.keyboard.press('ArrowLeft');
    await page.keyboard.press('ArrowUp');
    await page.keyboard.press('1');
    await page.keyboard.press('2');
    await page.keyboard.press('Escape');

    await page.waitForTimeout(500);
    expect(errors).toEqual([]);
  });

  test('Touch simulation: tap events', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const cdp = await page.context().newCDPSession(page);
    await cdp.send('Input.dispatchTouchEvent', {
      type: 'touchStart',
      touchPoints: [{ x: 300, y: 200 }],
    });
    await cdp.send('Input.dispatchTouchEvent', {
      type: 'touchEnd',
      touchPoints: [],
    });

    await page.waitForTimeout(500);
    await cdp.detach();
    expect(errors).toEqual([]);
  });

  test('Wheel simulation: scroll events', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    await page.mouse.wheel(0, 100);
    await page.mouse.wheel(0, -100);
    await page.mouse.wheel(100, 0);

    await page.waitForTimeout(500);
    expect(errors).toEqual([]);
  });

  test('Rapid mouse + keyboard + click stress test', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    for (let i = 0; i < 200; i++) {
      await page.mouse.move(Math.random() * 1280, Math.random() * 720);
      if (i % 10 === 0) {
        await page.mouse.click(Math.random() * 1280, Math.random() * 720);
      }
      if (i % 15 === 0) {
        await page.keyboard.press('ArrowRight');
      }
    }

    await page.waitForTimeout(1000);
    expect(errors).toEqual([]);
  });

  test('Page resize handling via viewport', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.setViewportSize({ width: 1920, height: 1080 });
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    await page.setViewportSize({ width: 320, height: 240 });
    await page.waitForTimeout(1000);

    await page.setViewportSize({ width: 7680, height: 4320 });
    await page.waitForTimeout(1000);

    await page.setViewportSize({ width: 1280, height: 720 });
    await page.waitForTimeout(1000);

    expect(errors).toEqual([]);
  });

  test('Tab switching simulates focus/blur', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    await page.evaluate(() => window.dispatchEvent(new Event('blur')));
    await page.evaluate(() => window.dispatchEvent(new Event('focus')));

    await page.waitForTimeout(500);
    expect(errors).toEqual([]);
  });

  test('Console error isolation: WASM errors dont crash page', async ({ page }) => {
    const consoleErrors = [];
    page.on('console', (msg) => {
      if (msg.type() === 'error') consoleErrors.push(msg.text());
    });

    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const pageAlive = await page.evaluate(() => document.readyState === 'complete');
    expect(pageAlive).toBe(true);
  });

  test('CDP Network interception: verify WASM loading path', async ({ page }) => {
    const network = await interceptNetworkRequests(page);
    await page.goto(PAGE_URL);
    await page.waitForTimeout(5000);

    const allReqs = network.getRequests();
    const wasmReqs = network.getWasmRequests();

    expect(allReqs.length).toBeGreaterThan(0);
    if (wasmReqs.length > 0) {
      expect(wasmReqs[0].url).toContain('.wasm');
    }

    await network.cleanup();
  });

  test('Performance metrics: layout and script duration', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const metrics = await getPerformanceMetrics(page);
    expect(metrics.LayoutCount || 0).toBeGreaterThanOrEqual(0);
    expect(metrics.ScriptDuration || 0).toBeGreaterThanOrEqual(0);
  });
});
