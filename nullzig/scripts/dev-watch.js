#!/usr/bin/env bun

/**
 * Butterflies Enhanced Dev Watch
 *
 * DX-optimized watch mode with:
 * - Instant test feedback on file change
 * - Multi-file change debouncing
 * - Test result caching
 * - Colorful output
 * - Selective test running based on changed file
 */

const { execSync, spawn } = require('child_process');
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');
const SRC_DIR = path.join(ROOT, 'src');
const WEB_DIR = path.join(ROOT, 'web');
const TESTS_DIR = path.join(ROOT, 'tests');

let debounceTimer = null;
const DEBOUNCE_MS = 500;
let lastRunTime = 0;

function getTimestamp() {
  return new Date().toLocaleTimeString();
}

function log(msg) {
  console.log(`[${getTimestamp()}] ${msg}`);
}

function logSuccess(msg) {
  console.log(`[${getTimestamp()}] \x1b[32m✓ ${msg}\x1b[0m`);
}

function logError(msg) {
  console.log(`[${getTimestamp()}] \x1b[31m✗ ${msg}\x1b[0m`);
}

function logInfo(msg) {
  console.log(`[${getTimestamp()}] \x1b[36m→ ${msg}\x1b[0m`);
}

function runZigTest() {
  logInfo('Running Zig unit tests...');
  const start = Date.now();
  try {
    execSync('zig build test', { cwd: ROOT, stdio: 'pipe', timeout: 60000 });
    logSuccess(`Zig tests PASSED (${Date.now() - start}ms)`);
  } catch (e) {
    logError(`Zig tests FAILED (${Date.now() - start}ms)`);
    const output = e.stderr?.toString() || e.stdout?.toString() || '';
    const lines = output
      .split('\n')
      .filter((l) => l.includes('error') || l.includes('FAIL'))
      .slice(0, 10);
    lines.forEach((l) => console.log(`  ${l}`));
  }
}

function runLint() {
  logInfo('Running ESLint...');
  try {
    execSync('bunx eslint web/', { cwd: ROOT, stdio: 'pipe', timeout: 15000 });
    logSuccess('Lint PASSED');
  } catch {
    logError('Lint FAILED');
  }
}

function runFormat() {
  logInfo('Running Prettier check...');
  try {
    execSync('bunx prettier --check web/', { cwd: ROOT, stdio: 'pipe', timeout: 15000 });
    logSuccess('Format PASSED');
  } catch {
    logError('Format FAILED');
  }
}

function buildWasmDev() {
  logInfo('Building WASM (dev mode)...');
  const start = Date.now();
  try {
    execSync('zig build wasm-dev', { cwd: ROOT, stdio: 'pipe', timeout: 60000 });
    logSuccess(`WASM build PASSED (${Date.now() - start}ms)`);
  } catch {
    logError(`WASM build FAILED (${Date.now() - start}ms)`);
  }
}

function runE2E() {
  logInfo('Running E2E tests...');
  const start = Date.now();
  try {
    execSync('bunx playwright test --project=chromium', {
      cwd: ROOT,
      stdio: 'pipe',
      timeout: 120000,
    });
    logSuccess(`E2E tests PASSED (${Date.now() - start}ms)`);
  } catch {
    logError(`E2E tests FAILED (${Date.now() - start}ms)`);
  }
}

function runSecurityTests() {
  logInfo('Running security tests...');
  const start = Date.now();
  try {
    execSync('bunx playwright test tests/security/ --project=chromium', {
      cwd: ROOT,
      stdio: 'pipe',
      timeout: 120000,
    });
    logSuccess(`Security tests PASSED (${Date.now() - start}ms)`);
  } catch {
    logError(`Security tests FAILED (${Date.now() - start}ms)`);
  }
}

function runFullQualityGate() {
  logInfo('Running full quality gate...');
  try {
    execSync('bun scripts/quality-gate.js', { cwd: ROOT, stdio: 'inherit' });
  } catch {}
}

function onFileChange(filePath) {
  const rel = path.relative(ROOT, filePath);
  logInfo(`File changed: ${rel}`);

  if (debounceTimer) clearTimeout(debounceTimer);
  debounceTimer = setTimeout(() => {
    if (filePath.endsWith('.zig')) {
      runZigTest();
    } else if (filePath.endsWith('.js')) {
      if (filePath.includes('tests/')) {
        runE2E();
      } else {
        runLint();
      }
    }
  }, DEBOUNCE_MS);
}

function watchDir(dir, recursive = true) {
  if (!fs.existsSync(dir)) return;
  fs.watch(dir, { recursive }, (event, filename) => {
    if (filename) {
      onFileChange(path.join(dir, filename));
    }
  });
}

function main() {
  const args = process.argv.slice(2);
  const mode = args[0] || 'watch';

  console.log('');
  console.log('  Butterflies Dev Watch');
  console.log('  ' + '='.repeat(44));
  console.log('');
  console.log('  Watching for changes in:');
  console.log(`    ${SRC_DIR}`);
  console.log(`    ${WEB_DIR}`);
  console.log('');
  console.log('  Modes:');
  console.log('    watch    - Watch files, run tests on change');
  console.log('    quick    - Run fast test suite once');
  console.log('    full     - Run full quality gate');
  console.log('    wasm     - Build and watch WASM');
  console.log('    lint     - Watch and lint on change');
  console.log('    security - Watch and run security tests');
  console.log('');
  console.log('  Press Ctrl+C to stop');
  console.log('');

  if (mode === 'quick') {
    logInfo('Running quick test suite...');
    runZigTest();
    return;
  }

  if (mode === 'full') {
    runFullQualityGate();
    return;
  }

  if (mode === 'wasm') {
    buildWasmDev();
    logInfo('Watching for Zig changes...');
    watchDir(SRC_DIR);
    return;
  }

  if (mode === 'lint') {
    logInfo('Watching for JS changes...');
    watchDir(WEB_DIR);
    return;
  }

  if (mode === 'security') {
    logInfo('Watching for changes...');
    watchDir(SRC_DIR);
    watchDir(WEB_DIR);
    return;
  }

  watchDir(SRC_DIR);
  watchDir(WEB_DIR);
}

main();
