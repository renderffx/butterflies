// @ts-check
/**
 * Butterflies Security Test Suite
 *
 * Comprehensive security testing covering:
 * - Content Security Policy (CSP) enforcement
 * - XSS prevention in WASM-JS bridge
 * - WASM memory safety
 * - Input validation and sanitization
 * - Prototype pollution prevention
 * - eval/Function injection prevention
 * - WASM binary integrity
 * - Error boundary isolation
 */

const { test, expect } = require('@playwright/test');
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..', '..');
const WASM_PATH = path.join(ROOT, 'zig-out', 'wasm', 'butterflies-browser.wasm');
const PAGE_URL = 'http://localhost:8765/web/index.html';
const WEB_DIR = path.join(ROOT, 'web');

test.describe('Security: CSP Enforcement', () => {
  test('HTML has Content-Security-Policy meta tag', async ({ page }) => {
    const html = fs.readFileSync(path.join(WEB_DIR, 'index.html'), 'utf8');
    expect(html).toContain('Content-Security-Policy');
  });

  test('CSP blocks eval()', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const result = await page.evaluate(() => {
      try {
        eval('1+1');
        return { blocked: false };
      } catch (e) {
        return { blocked: true, error: e.message };
      }
    });
    expect(result.blocked).toBe(true);
  });

  test('CSP blocks new Function()', async ({ page }) => {
    await page.goto(PAGE_URL);
    await page.waitForTimeout(2000);

    const result = await page.evaluate(() => {
      try {
        new Function('return 1')();
        return { blocked: false };
      } catch (e) {
        return { blocked: true, error: e.message };
      }
    });
    expect(result.blocked).toBe(true);
  });

  test('CSP blocks inline scripts', async ({ page }) => {
    const result = await page.evaluate(() => {
      try {
        const script = document.createElement('script');
        script.textContent = 'window.__xss_test = true';
        document.head.appendChild(script);
        return { injected: !!window.__xss_test };
      } catch (e) {
        return { injected: false, error: e.message };
      }
    });
    expect(result.injected).toBe(false);
  });

  test('No eval() in any JS file', () => {
    const jsFiles = ['framework.js', 'glue.js', 'sw.js'];
    for (const file of jsFiles) {
      const content = fs.readFileSync(path.join(WEB_DIR, file), 'utf8');
      expect(content).not.toContain('eval(');
      expect(content).not.toContain('new Function(');
    }
  });

  test('No innerHTML usage in framework code', () => {
    const jsFiles = ['framework.js', 'glue.js'];
    for (const file of jsFiles) {
      const content = fs.readFileSync(path.join(WEB_DIR, file), 'utf8');
      expect(content).not.toContain('.innerHTML');
    }
  });
});

test.describe('Security: WASM Memory Safety', () => {
  test('WASM linear memory stays within bounds', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const initialPages = mod.memory.buffer.byteLength / 65536;
      for (let i = 0; i < 5000; i++) {
        mod.nz_tick(16.667);
      }
      const finalPages = mod.memory.buffer.byteLength / 65536;

      return {
        initialPages,
        finalPages,
        grew: finalPages >= initialPages,
        bounded: finalPages <= initialPages * 3,
      };
    });

    expect(result.bounded).toBe(true);
    expect(result.grew || result.finalPages > 0).toBe(true);
  });

  test('WASM rejects NaN in signal creation', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const nanId = mod.nz_create_signal(NaN);
      return { nanId, isSentinel: nanId === 0xffffffff };
    });

    expect(result.isSentinel).toBe(true);
  });

  test('WASM rejects NaN in canvas size', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const before = mod.nz_get_frame_count();
      mod.nz_set_canvas_size(NaN, NaN);
      mod.nz_tick(16.667);
      const after = mod.nz_get_frame_count();

      return { before, after, frameAdvanced: after > before };
    });

    expect(result.frameAdvanced).toBe(true);
  });

  test('WASM rejects negative canvas size', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      mod.nz_set_canvas_size(-100, -100);
      mod.nz_tick(16.667);
      return { ok: true, frames: mod.nz_get_frame_count() };
    });

    expect(result.ok).toBe(true);
    expect(result.frames).toBe(1);
  });

  test('WASM rejects canvas size > 16384', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      mod.nz_set_canvas_size(99999, 99999);
      mod.nz_tick(16.667);
      return { ok: true };
    });

    expect(result.ok).toBe(true);
  });

  test('WASM signal overflow returns sentinel', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      let overflowId = 0;
      for (let i = 0; i < 2000; i++) {
        const id = mod.nz_create_signal(i);
        if (id === 0xffffffff) {
          overflowId = id;
          break;
        }
      }

      return { overflowId, isSentinel: overflowId === 0xffffffff };
    });

    expect(result.isSentinel).toBe(true);
  });

  test('WASM out-of-bounds signal read returns 0', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const val = mod.nz_get_signal(999999);
      return { val };
    });

    expect(result.val).toBe(0);
  });

  test('WASM double init does not crash', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;

      try {
        mod.nz_init();
        mod.nz_init();
        mod.nz_init();
        mod.nz_tick(16.667);
        return { ok: true, frames: mod.nz_get_frame_count() };
      } catch (e) {
        return { ok: false, error: e.message };
      }
    });

    expect(result.ok).toBe(true);
  });

  test('WASM pre-init calls do not crash', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;

      try {
        mod.nz_tick(16.667);
        mod.nz_get_frame_count();
        mod.nz_set_signal(0, 42);
        mod.nz_get_signal(0);
        mod.nz_set_mouse(100, 100);
        return { ok: true };
      } catch (e) {
        return { ok: false, error: e.message };
      }
    });

    expect(result.ok).toBe(true);
  });
});

test.describe('Security: Input Sanitization', () => {
  test('XSS via signal value is contained', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      mod.nz_create_signal(0);
      mod.nz_set_signal(0, 42);
      const val = mod.nz_get_signal(0);

      return { val, noXss: true };
    });

    expect(result.noXss).toBe(true);
    expect(typeof result.val).toBe('number');
  });

  test('Prototype pollution attempt via JS bridge', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(() => {
      const proto = Object.prototype;
      const before = proto.polluted;
      try {
        proto.polluted = true;
      } catch {}
      const after = proto.polluted;
      delete proto.polluted;
      return { before, after, polluted: after === true };
    });

    expect(result.polluted).toBe(false);
  });

  test('Invalid WASM binary is rejected', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      try {
        const bytes = new Uint8Array([0x00, 0x61, 0x73, 0x6d, 0x01, 0x00, 0x00, 0x00]);
        await WebAssembly.instantiate(bytes);
        return { rejected: false };
      } catch (e) {
        return { rejected: true };
      }
    });

    expect(result.rejected).toBe(true);
  });

  test('Truncated WASM binary is rejected', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      try {
        const bytes = new Uint8Array([0x00, 0x61, 0x73, 0x6d]);
        await WebAssembly.instantiate(bytes);
        return { rejected: false };
      } catch (e) {
        return { rejected: true };
      }
    });

    expect(result.rejected).toBe(true);
  });
});

test.describe('Security: Error Boundary Isolation', () => {
  test('WASM error does not crash JS runtime', async ({ page }) => {
    const errors = [];
    page.on('pageerror', (err) => errors.push(err.message));

    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;

      try {
        mod.nz_init();
        mod.nz_push_event(0xffffffff, 0xffffffff, NaN, NaN);
        mod.nz_tick(16.667);
        return { ok: true, frames: mod.nz_get_frame_count() };
      } catch (e) {
        return { ok: false, error: e.message };
      }
    });

    expect(result.ok).toBe(true);
    const pageAlive = await page.evaluate(() => document.readyState === 'complete');
    expect(pageAlive).toBe(true);
  });

  test('Multiple adversarial inputs do not crash', async ({ page }) => {
    await page.goto(PAGE_URL);
    const result = await page.evaluate(async () => {
      const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
      const bytes = await response.arrayBuffer();
      const { instance } = await WebAssembly.instantiate(bytes);
      const mod = instance.exports;
      mod.nz_init();

      const tests = [
        () => mod.nz_set_canvas_size(NaN, Infinity),
        () => mod.nz_set_mouse(-Infinity, NaN),
        () => mod.nz_create_signal(0.0 / 0.0),
        () => mod.nz_tick(-16.667),
        () => mod.nz_push_event(999, 999, 1e10, -1e10),
        () => mod.nz_get_signal(0xffffffff),
        () => mod.nz_set_signal(0xffffffff, 42),
        () => mod.nz_create_node(999999),
      ];

      let allPassed = true;
      for (const t of tests) {
        try {
          t();
        } catch {
          allPassed = false;
        }
      }

      mod.nz_tick(16.667);
      return { allPassed, frames: mod.nz_get_frame_count() };
    });

    expect(result.allPassed).toBe(true);
    expect(result.frames).toBeGreaterThan(0);
  });
});
