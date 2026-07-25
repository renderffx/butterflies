#!/usr/bin/env bun

/**
 * Butterflies Build Verify
 *
 * Comprehensive build verification that checks everything
 * builds correctly across all target modes.
 */

const { execSync } = require('child_process');
const fs = require('fs');
const path = require('path');

const ROOT = path.join(__dirname, '..');

const BUILD_TARGETS = [
  { name: 'Debug', cmd: 'zig build' },
  { name: 'ReleaseFast', cmd: 'zig build release' },
  { name: 'ReleaseSafe', cmd: 'zig build release-safe' },
  { name: 'ReleaseSmall', cmd: 'zig build release-small' },
  { name: 'WASM Browser', cmd: 'zig build wasm-browser' },
  { name: 'WASM Dev', cmd: 'zig build wasm-dev' },
];

const WASM_SIZE_LIMIT = 2 * 1024 * 1024;

function main() {
  console.log('');
  console.log('  Butterflies Build Verification');
  console.log('  ' + '='.repeat(50));
  console.log('');

  let allPassed = true;

  for (const target of BUILD_TARGETS) {
    process.stdout.write(`  Building ${target.name}... `);
    const start = Date.now();
    try {
      execSync(target.cmd, { cwd: ROOT, stdio: 'pipe', timeout: 120000 });
      const dur = Date.now() - start;
      console.log(`OK (${dur}ms)`);
    } catch (e) {
      console.log('FAILED');
      allPassed = false;
      const err = e.stderr?.toString()?.split('\n').slice(0, 5).join('\n') || e.message;
      console.log(`    ${err}`);
    }
  }

  console.log('');
  console.log('  WASM Binary Check:');
  const wasmPath = path.join(ROOT, 'zig-out', 'wasm', 'butterflies-browser.wasm');
  if (fs.existsSync(wasmPath)) {
    const size = fs.statSync(wasmPath).size;
    const sizeKB = (size / 1024).toFixed(1);
    const withinBudget = size <= WASM_SIZE_LIMIT;
    console.log(`    Size: ${sizeKB}KB (limit: ${(WASM_SIZE_LIMIT / 1024).toFixed(0)}KB)`);
    console.log(`    Status: ${withinBudget ? 'WITHIN BUDGET' : 'EXCEEDS BUDGET'}`);
    if (!withinBudget) allPassed = false;
  } else {
    console.log('    WASM binary not found');
    allPassed = false;
  }

  console.log('');
  if (allPassed) {
    console.log('  BUILD VERIFICATION: ALL PASSED');
  } else {
    console.log('  BUILD VERIFICATION: FAILED');
  }
  console.log('');

  process.exit(allPassed ? 0 : 1);
}

main();
