#!/usr/bin/env bun

/**
 * Butterflies Enhanced Quality Gate
 *
 * 7-phase quality gate with all checks:
 * Phase 1: Compilation (all targets)
 * Phase 2: Unit Tests (all optimization levels)
 * Phase 3: Code Quality (lint, format)
 * Phase 4: WASM Size Budget
 * Phase 5: E2E Tests (multi-browser)
 * Phase 6: Security Tests
 * Phase 7: Performance Tests
 * Phase 8: Accessibility Tests
 * Phase 9: BDD Tests
 * Phase 10: CDP Browser Tests
 * Phase 11: Coverage Analysis
 * Phase 12: Performance Benchmarks
 */

const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');
const REPORT_DIR = path.join(ROOT, 'test-results', 'quality');

function run(name, cmd, opts = {}) {
  const start = Date.now();
  try {
    execSync(cmd, { cwd: ROOT, stdio: 'pipe', timeout: opts.timeout || 120000, ...opts });
    return { name, pass: true, duration: Date.now() - start, error: null };
  } catch (e) {
    return {
      name,
      pass: false,
      duration: Date.now() - start,
      error: e.stderr?.toString() || e.message,
    };
  }
}

function main() {
  console.log('');
  console.log('  Butterflies Quality Gate - Nuclear Edition');
  console.log('  ' + '='.repeat(50));
  console.log('');

  if (!fs.existsSync(REPORT_DIR)) {
    fs.mkdirSync(REPORT_DIR, { recursive: true });
  }

  const results = [];
  let allPassed = true;

  function check(name, result) {
    results.push(result);
    const icon = result.pass ? '  OK' : 'FAIL';
    const dur = `(${result.duration}ms)`;
    console.log(`  [${icon}] ${name} ${dur}`);
    if (!result.pass) {
      allPassed = false;
      if (result.error) {
        const errLines = result.error.split('\n').slice(0, 5).join('\n');
        console.log(`         ${errLines}`);
      }
    }
  }

  console.log('Phase 1: Compilation\n');
  check('Zig Build (Debug)', run('zig-build', 'zig build'));
  check('Zig Build (ReleaseFast)', run('zig-build-release', 'zig build release'));
  check('Zig Build (ReleaseSafe)', run('zig-build-safe', 'zig build release-safe'));
  check('Zig Build (ReleaseSmall)', run('zig-build-small', 'zig build release-small'));
  check('WASM Browser Build', run('wasm-build', 'zig build wasm-browser'));

  console.log('\nPhase 2: Test Suites\n');
  check('Zig Tests (Debug)', run('zig-test', 'zig build test', { timeout: 120000 }));
  check(
    'Zig Tests (ReleaseSafe)',
    run('zig-test-safe', 'zig build test-safe', { timeout: 120000 }),
  );

  console.log('\nPhase 3: Code Quality\n');
  check('ESLint', run('lint', 'bunx eslint web/'));
  check('Prettier Format', run('format', 'bunx prettier --check web/'));

  console.log('\nPhase 4: WASM Size Budget\n');
  const wasmPath = path.join(ROOT, 'zig-out', 'wasm', 'butterflies-browser.wasm');
  if (fs.existsSync(wasmPath)) {
    const wasmSize = fs.statSync(wasmPath).size;
    const sizeMB = (wasmSize / 1024 / 1024).toFixed(2);
    const withinBudget = wasmSize <= 2 * 1024 * 1024;
    check(`WASM Size (${sizeMB}MB / 2MB limit)`, {
      name: 'wasm-size',
      pass: withinBudget,
      duration: 0,
      error: withinBudget ? null : `WASM binary ${sizeMB}MB exceeds 2MB budget`,
    });
  } else {
    check('WASM Size', {
      name: 'wasm-size',
      pass: false,
      duration: 0,
      error: 'WASM binary not found',
    });
  }

  console.log('\nPhase 5: E2E Tests (Multi-Browser)\n');
  check(
    'Playwright E2E (Chromium)',
    run('e2e-chromium', 'bunx playwright test --project=chromium', { timeout: 120000 }),
  );
  check(
    'Playwright E2E (Firefox)',
    run('e2e-firefox', 'bunx playwright test --project=firefox', { timeout: 120000 }),
  );
  check(
    'Playwright E2E (WebKit)',
    run('e2e-webkit', 'bunx playwright test --project=webkit', { timeout: 120000 }),
  );

  console.log('\nPhase 6: Browser Edge Cases\n');
  check(
    'Edge Case Tests',
    run('edge-cases', 'bunx playwright test tests/browser/', { timeout: 120000 }),
  );

  console.log('\nPhase 7: Integration Tests\n');
  check(
    'Full Architecture Integration',
    run('integration', 'bunx playwright test tests/integration/', { timeout: 120000 }),
  );

  console.log('\nPhase 8: Security Tests\n');
  check(
    'Security Suite',
    run('security', 'bunx playwright test tests/security/ --project=chromium', { timeout: 120000 }),
  );

  console.log('\nPhase 9: CDP Browser Tests\n');
  check(
    'CDP Tests',
    run('cdp', 'bunx playwright test tests/browser/cdp-browser.spec.js --project=chromium', {
      timeout: 120000,
    }),
  );

  console.log('\nPhase 10: Performance Regression\n');
  check(
    'Performance Tests',
    run('perf', 'bunx playwright test tests/performance/ --project=chromium', { timeout: 120000 }),
  );

  console.log('\nPhase 11: Accessibility Tests\n');
  check(
    'A11y Tests',
    run('a11y', 'bunx playwright test tests/accessibility/ --project=chromium', {
      timeout: 120000,
    }),
  );

  console.log('\nPhase 12: BDD Step Definitions\n');
  check(
    'BDD Tests',
    run('bdd', 'bunx playwright test features/steps/ --project=chromium', { timeout: 120000 }),
  );

  console.log('\nPhase 13: Coverage Analysis\n');
  const coverageResult = run('coverage', 'bun scripts/coverage.js --threshold=80', {
    timeout: 60000,
  });
  check('Test Coverage (>=80%)', coverageResult);

  console.log('\nPhase 14: Performance Benchmarks\n');
  check('Zig Benchmark', run('bench', 'zig build bench', { timeout: 120000 }));

  const totalDuration = results.reduce((sum, r) => sum + r.duration, 0);
  const passedCount = results.filter((r) => r.pass).length;

  const summary = {
    timestamp: new Date().toISOString(),
    overall: allPassed ? 'PASS' : 'FAIL',
    passed: passedCount,
    total: results.length,
    totalDuration,
    gates: results.map((r) => ({
      name: r.name,
      pass: r.pass,
      duration: r.duration,
    })),
  };

  if (!fs.existsSync(REPORT_DIR)) fs.mkdirSync(REPORT_DIR, { recursive: true });
  fs.writeFileSync(
    path.join(REPORT_DIR, 'quality-gate-report.json'),
    JSON.stringify(summary, null, 2),
  );

  console.log('');
  console.log('  ' + '='.repeat(50));
  if (allPassed) {
    console.log(`  ALL ${results.length} QUALITY GATES PASSED (${totalDuration}ms)`);
  } else {
    const failedCount = results.length - passedCount;
    console.log(`  QUALITY GATES FAILED: ${failedCount}/${results.length} failed`);
  }
  console.log('  ' + '='.repeat(50));
  console.log(`  Report: ${path.join(REPORT_DIR, 'quality-gate-report.json')}`);
  console.log('');

  process.exit(allPassed ? 0 : 1);
}

main();
