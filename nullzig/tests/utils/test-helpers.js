// @ts-check
/**
 * Butterflies Test Helpers
 *
 * Shared utilities for all test suites.
 */

const { expect } = require('@playwright/test');
const path = require('path');

const ROOT = path.join(__dirname, '..', '..');
const WASM_PATH = path.join(ROOT, 'zig-out', 'wasm', 'butterflies-browser.wasm');
const PAGE_URL = 'http://localhost:8765/web/index.html';

/**
 * Load WASM and return initialized exports
 */
async function loadAndInit(page) {
  return page.evaluate(async () => {
    const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
    if (!response.ok) throw new Error('WASM load failed');
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes);
    instance.exports.nz_init();
    return {
      mod: instance.exports,
      memorySize: instance.exports.memory.buffer.byteLength,
    };
  });
}

/**
 * Run N frames and return timing data
 */
async function benchmarkFrames(page, frames = 1000) {
  return page.evaluate((n) => {
    const times = [];
    for (let i = 0; i < n; i++) {
      const t0 = performance.now();
      mod.nz_tick(16.667);
      times.push(performance.now() - t0);
    }
    return times;
  }, frames);
}

/**
 * Assert no page errors occurred
 */
function assertNoErrors(errors) {
  expect(errors).toEqual([]);
}

/**
 * Assert WASM binary is within size budget
 */
function assertWasmSizeBudget(maxBytes = 2 * 1024 * 1024) {
  const fs = require('fs');
  expect(fs.existsSync(WASM_PATH)).toBe(true);
  const size = fs.statSync(WASM_PATH).size;
  expect(size).toBeLessThanOrEqual(maxBytes);
  return size;
}

/**
 * Wait for WASM module to be ready in page
 */
async function waitForWasmReady(page, timeout = 15000) {
  await page.goto(PAGE_URL);
  await page.waitForFunction(
    () => {
      return window.__nz_test_results !== undefined || document.querySelector('#log');
    },
    { timeout },
  );
}

/**
 * Collect all page errors during a callback
 */
async function withErrorCollection(page, fn) {
  const errors = [];
  const consoleErrors = [];
  page.on('pageerror', (err) => errors.push(err.message));
  page.on('console', (msg) => {
    if (msg.type() === 'error') consoleErrors.push(msg.text());
  });
  try {
    const result = await fn();
    return { result, errors, consoleErrors };
  } finally {
    page.removeAllListeners('pageerror');
    page.removeAllListeners('console');
  }
}

/**
 * Create a WASM instance for direct testing
 */
async function createWasmInstance(page) {
  return page.evaluate(async () => {
    const response = await fetch('../zig-out/wasm/butterflies-browser.wasm');
    const bytes = await response.arrayBuffer();
    const { instance } = await WebAssembly.instantiate(bytes);
    instance.exports.nz_init();
    return instance.exports;
  });
}

module.exports = {
  ROOT,
  WASM_PATH,
  PAGE_URL,
  loadAndInit,
  benchmarkFrames,
  assertNoErrors,
  assertWasmSizeBudget,
  waitForWasmReady,
  withErrorCollection,
  createWasmInstance,
};
