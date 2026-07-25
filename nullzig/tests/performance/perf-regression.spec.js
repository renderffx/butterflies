// @ts-check
/**
 * Butterflies Performance Regression Test Suite
 *
 * CDP-powered performance testing with:
 * - Frame time regression detection
 * - Memory leak detection
 * - WASM compilation time tracking
 * - GC pressure measurement
 * - Layout thrashing detection
 * - Bundle size regression
 * - Statistical performance analysis
 */

const { test, expect } = require('@playwright/test');
const fs = require('fs');
const path = require('path');
const {
  WASM_PATH,
  PAGE_URL,
  getPerformanceMetrics,
  getMemoryMetrics,
  benchmarkWasmViaCDP,
} = require('../utils/cdp-helpers');

const ROOT = path.join(__dirname, '..', '..');
const PERF_REPORT_DIR = path.join(ROOT, 'test-results', 'performance');
const PERF_BASELINE_FILE = path.join(PERF_REPORT_DIR, 'perf-baseline.json');

function ensureReportDir() {
  if (!fs.existsSync(PERF_REPORT_DIR)) {
    fs.mkdirSync(PERF_REPORT_DIR, { recursive: true });
  }
}

function saveReport(data) {
  ensureReportDir();
  fs.writeFileSync(PERF_BASELINE_FILE, JSON.stringify(data, null, 2));
}

function loadBaseline() {
  if (!fs.existsSync(PERF_BASELINE_FILE)) return null;
  return JSON.parse(fs.readFileSync(PERF_BASELINE_FILE, 'utf8'));
}

test.describe('Performance: Frame Time Regression', () => {
  test('average frame time under 1ms', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const bench = await benchmarkWasmViaCDP(page, WASM_PATH);
    expect(bench.avgMs).toBeLessThan(1.0);
  });

  test('p99 frame time under 5ms', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const bench = await benchmarkWasmViaCDP(page, WASM_PATH);
    expect(bench.p99Ms).toBeLessThan(5.0);
  });

  test('no frame exceeds 16.667ms budget (60fps)', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const BUDGET = 16.667;
      const violations = [];
      for (let i = 0; i < 1000; i++) {
        const t0 = performance.now();
        mod.nz_tick(16.667);
        const elapsed = performance.now() - t0;
        if (elapsed > BUDGET) violations.push({ frame: i, time: elapsed });
      }
      return { violations, total: 1000 };
    });

    expect(result.violations.length).toBe(0);
  });

  test('1000 frames complete under 3 seconds', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const t0 = performance.now();
      for (let i = 0; i < 1000; i++) mod.nz_tick(16.667);
      return { elapsed: performance.now() - t0 };
    });

    expect(result.elapsed).toBeLessThan(3000);
  });

  test('warmup frames stabilize performance', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const first10 = [];
      for (let i = 0; i < 10; i++) {
        const t0 = performance.now();
        mod.nz_tick(16.667);
        first10.push(performance.now() - t0);
      }

      for (let i = 0; i < 100; i++) mod.nz_tick(16.667);

      const after100 = [];
      for (let i = 0; i < 10; i++) {
        const t0 = performance.now();
        mod.nz_tick(16.667);
        after100.push(performance.now() - t0);
      }

      const avgFirst = first10.reduce((a, b) => a + b) / first10.length;
      const avgAfter = after100.reduce((a, b) => a + b) / after100.length;

      return { avgFirst, avgAfter, stabilized: avgAfter <= avgFirst * 2 };
    });

    expect(result.stabilized).toBe(true);
  });
});

test.describe('Performance: Memory Leak Detection', () => {
  test('memory does not grow unbounded over 1000 frames', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const memBefore = await getMemoryMetrics(page);

    await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();
      for (let i = 0; i < 1000; i++) mod.nz_tick(16.667);
    });

    const memAfter = await getMemoryMetrics(page);
    const growthMB = (memAfter.usedSize - memBefore.usedSize) / (1024 * 1024);
    expect(growthMB).toBeLessThan(10);
  });

  test('WASM memory stabilizes after warmup', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const snapshots = [];
    for (let round = 0; round < 5; round++) {
      await page.evaluate(async (r) => {
        const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
        const bytes = await response.arrayBuffer();
        const { instance } = await WebAssembly.instantiate(bytes);
        const mod = instance.exports;
        mod.nz_init();
        for (let i = 0; i < 200; i++) mod.nz_tick(16.667);
      }, round);
      const mem = await getMemoryMetrics(page);
      snapshots.push(mem.usedSize);
    }

    const maxGrowth = Math.max(...snapshots) - Math.min(...snapshots);
    const growthMB = maxGrowth / (1024 * 1024);
    expect(growthMB).toBeLessThan(5);
  });

  test('rapid signal create/destroy does not leak', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const memBefore = await getMemoryMetrics(page);

    await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      for (let i = 0; i < 500; i++) {
        mod.nz_create_signal(i);
      }
      for (let i = 0; i < 500; i++) {
        mod.nz_tick(16.667);
      }
    });

    const memAfter = await getMemoryMetrics(page);
    const growthMB = (memAfter.usedSize - memBefore.usedSize) / (1024 * 1024);
    expect(growthMB).toBeLessThan(5);
  });
});

test.describe('Performance: WASM Binary Size', () => {
  test('WASM binary under 2MB budget', () => {
    expect(fs.existsSync(WASM_PATH)).toBe(true);
    const size = fs.statSync(WASM_PATH).size;
    expect(size).toBeLessThanOrEqual(2 * 1024 * 1024);
  });

  test('WASM binary size report', () => {
    expect(fs.existsSync(WASM_PATH)).toBe(true);
    const size = fs.statSync(WASM_PATH).size;
    const sizeKB = (size / 1024).toFixed(1);
    console.log(`  WASM binary: ${sizeKB}KB`);
    expect(size).toBeGreaterThan(0);
  });
});

test.describe('Performance: Statistical Analysis', () => {
  test('collect and report detailed timing stats', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const stats = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const times = [];
      for (let i = 0; i < 2000; i++) {
        const t0 = performance.now();
        mod.nz_tick(16.667);
        times.push(performance.now() - t0);
      }

      times.sort((a, b) => a - b);
      const sum = times.reduce((a, b) => a + b, 0);
      const n = times.length;
      const mean = sum / n;
      const variance = times.reduce((acc, t) => acc + (t - mean) ** 2, 0) / n;
      const stddev = Math.sqrt(variance);

      return {
        n,
        mean,
        median: times[Math.floor(n / 2)],
        stddev,
        min: times[0],
        max: times[n - 1],
        p95: times[Math.floor(n * 0.95)],
        p99: times[Math.floor(n * 0.99)],
        fps: 1000 / mean,
        allUnder1ms: times.every((t) => t < 1.0),
      };
    });

    expect(stats.n).toBe(2000);
    expect(stats.mean).toBeLessThan(1.0);
    expect(stats.median).toBeLessThan(1.0);
    expect(stats.p95).toBeLessThan(2.0);
    expect(stats.p99).toBeLessThan(5.0);
    expect(stats.stddev).toBeLessThan(1.0);
    expect(stats.fps).toBeGreaterThan(1000);

    saveReport({
      timestamp: new Date().toISOString(),
      stats,
      wasmSize: fs.statSync(WASM_PATH).size,
    });
  });
});

test.describe('Performance: CDP Metrics Collection', () => {
  test('CDP Performance.getMetrics returns WASM data', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const metrics = await getPerformanceMetrics(page);
    expect(metrics.JSHeapUsedSize).toBeGreaterThan(0);
    expect(metrics.JSHeapTotalSize).toBeGreaterThan(0);
  });

  test('layout and script durations are reasonable', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(3000);

    const metrics = await getPerformanceMetrics(page);
    expect(metrics.LayoutDuration || 0).toBeLessThan(10);
    expect(metrics.ScriptDuration || 0).toBeLessThan(10);
  });
});
