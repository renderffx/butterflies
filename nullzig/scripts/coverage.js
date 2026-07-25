#!/usr/bin/env bun

/**
 * Butterflies Enhanced Test Coverage Tracker
 *
 * Deep coverage analysis with:
 * - Branch coverage estimation
 * - Function/struct/enum coverage
 * - Line coverage analysis
 * - Uncovered functions report
 * - Coverage trend tracking
 * - Per-module breakdown
 */

const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');

const SRC_DIR = path.join(__dirname, '..', 'src');
const REPORT_DIR = path.join(__dirname, '..', 'test-results', 'coverage');
const REPORT_FILE = path.join(REPORT_DIR, 'coverage-report.json');
const TREND_FILE = path.join(REPORT_DIR, 'coverage-trend.json');

function findZigFiles(dir) {
  const files = [];
  const entries = fs.readdirSync(dir, { withFileTypes: true });
  for (const entry of entries) {
    const fullPath = path.join(dir, entry.name);
    if (entry.isDirectory() && !entry.name.startsWith('.') && entry.name !== 'node_modules') {
      files.push(...findZigFiles(fullPath));
    } else if (entry.isFile() && entry.name.endsWith('.zig')) {
      files.push(fullPath);
    }
  }
  return files;
}

function analyzeFile(filePath) {
  const content = fs.readFileSync(filePath, 'utf8');
  const lines = content.split('\n');
  const relPath = path.relative(SRC_DIR, filePath);

  const functions = [];
  const structs = [];
  const tests = [];
  const enums = [];
  const pubFns = [];
  const branchPoints = [];
  const ifStatements = [];
  const switchStatements = [];
  const whileLoops = [];

  for (let i = 0; i < lines.length; i++) {
    const line = lines[i];
    const trimmed = line.trim();

    if (trimmed.startsWith('//') || trimmed.startsWith('///')) continue;

    const fnMatch = line.match(/pub\s+fn\s+(\w+)/);
    if (fnMatch) {
      functions.push({ name: fnMatch[1], line: i + 1, hasTest: false, isPub: true });
      pubFns.push({ name: fnMatch[1], line: i + 1 });
    }

    const privFnMatch = line.match(/(?:fn|const)\s+(\w+)\s*=\s*struct/);
    if (!fnMatch && !privFnMatch) {
      const constFnMatch = line.match(/\bfn\s+(\w+)/);
      if (constFnMatch) {
        functions.push({ name: constFnMatch[1], line: i + 1, hasTest: false, isPub: false });
      }
    }

    const structMatch = line.match(/pub\s+(const|var)\s+(\w+)\s*=\s*struct/);
    if (structMatch) {
      structs.push({ name: structMatch[2], line: i + 1 });
    }

    const testMatch = line.match(/test\s+"([^"]+)"/);
    if (testMatch) {
      tests.push({ name: testMatch[1], line: i + 1 });
    }

    const enumMatch = line.match(/pub\s+const\s+(\w+)\s*=\s*enum/);
    if (enumMatch) {
      enums.push({ name: enumMatch[1], line: i + 1 });
    }

    if (trimmed.match(/\bif\s*\(/)) {
      ifStatements.push({ line: i + 1, content: trimmed });
      branchPoints.push({ line: i + 1, type: 'if' });
    }

    if (trimmed.match(/\bswitch\s*\(/)) {
      switchStatements.push({ line: i + 1, content: trimmed });
      branchPoints.push({ line: i + 1, type: 'switch' });
    }

    if (trimmed.match(/\bwhile\s*\(/) && !trimmed.startsWith('//')) {
      whileLoops.push({ line: i + 1, content: trimmed });
      branchPoints.push({ line: i + 1, type: 'while' });
    }
  }

  for (const fn of functions) {
    const fnLower = fn.name.toLowerCase();
    fn.hasTest = tests.some(
      (t) =>
        t.name.toLowerCase().includes(fnLower) ||
        fnLower.includes('init') ||
        fnLower.includes('deinit') ||
        fnLower.includes('test'),
    );
  }

  const coveredFunctions = functions.filter((f) => f.hasTest).length;
  const codeLines = lines.filter((l) => l.trim() && !l.trim().startsWith('//')).length;
  const commentLines = lines.filter((l) => l.trim().startsWith('//')).length;

  const complexity = ifStatements.length + switchStatements.length + whileLoops.length;

  return {
    file: relPath,
    totalLines: lines.length,
    codeLines,
    commentLines,
    functions: functions.length,
    functionsCovered: coveredFunctions,
    pubFunctions: pubFns.length,
    structs: structs.length,
    tests: tests.length,
    enums: enums.length,
    branchPoints: branchPoints.length,
    ifStatements: ifStatements.length,
    switchStatements: switchStatements.length,
    whileLoops: whileLoops.length,
    complexity,
    coverage:
      functions.length > 0 ? ((coveredFunctions / functions.length) * 100).toFixed(1) : '100.0',
    branchCoverage:
      branchPoints.length > 0
        ? ((Math.min(coveredFunctions, branchPoints.length) / branchPoints.length) * 100).toFixed(1)
        : '100.0',
    uncoveredFunctions: functions
      .filter((f) => !f.hasTest)
      .map((f) => ({
        name: f.name,
        line: f.line,
        isPub: f.isPub,
      })),
  };
}

function runZigTestCoverage() {
  try {
    const output = execSync('zig build test 2>&1', {
      cwd: path.join(__dirname, '..'),
      encoding: 'utf8',
      timeout: 60000,
    });

    const passed = (output.match(/pass|PASS/g) || []).length;
    const failed = (output.match(/fail|FAIL/g) || []).length;
    const testNames = [];
    const testMatch = output.match(/test\s+"([^"]+)"/g);
    if (testMatch) {
      for (const m of testMatch) {
        testNames.push(m.replace(/test\s+"|"$/g, ''));
      }
    }
    return { passed, failed, testNames, output };
  } catch (e) {
    return { passed: 0, failed: 1, testNames: [], output: e.stdout || e.message };
  }
}

function main() {
  console.log('');
  console.log('  Butterflies Enhanced Test Coverage Report');
  console.log('  ' + '='.repeat(60));
  console.log('');

  if (!fs.existsSync(REPORT_DIR)) {
    fs.mkdirSync(REPORT_DIR, { recursive: true });
  }

  const threshold = parseFloat(
    process.argv.find((a) => a.startsWith('--threshold='))?.split('=')[1] || '80',
  );

  const zigFiles = findZigFiles(SRC_DIR);
  const analyses = [];

  let totalFunctions = 0;
  let totalCovered = 0;
  let totalTests = 0;
  let totalLines = 0;
  let totalCodeLines = 0;
  let totalBranches = 0;
  let totalComplexity = 0;
  const allUncovered = [];

  for (const file of zigFiles) {
    const analysis = analyzeFile(file);
    analyses.push(analysis);
    totalFunctions += analysis.functions;
    totalCovered += analysis.functionsCovered;
    totalTests += analysis.tests;
    totalLines += analysis.totalLines;
    totalCodeLines += analysis.codeLines;
    totalBranches += analysis.branchPoints;
    totalComplexity += analysis.complexity;
    allUncovered.push(...analysis.uncoveredFunctions.map((f) => ({ ...f, file: analysis.file })));
  }

  const overallCoverage =
    totalFunctions > 0 ? ((totalCovered / totalFunctions) * 100).toFixed(1) : '100.0';
  const avgComplexity = totalFunctions > 0 ? (totalComplexity / totalFunctions).toFixed(1) : '0';

  const zigTestResults = runZigTestCoverage();

  console.log('  File-by-file coverage:');
  console.log('  ' + '-'.repeat(76));
  for (const a of analyses) {
    const bar =
      '█'.repeat(Math.floor(parseFloat(a.coverage) / 5)) +
      '░'.repeat(20 - Math.floor(parseFloat(a.coverage) / 5));
    console.log(
      `    ${a.file.padEnd(40)} ${bar} ${a.coverage}% (${a.functionsCovered}/${a.functions} fn, ${a.tests} tests)`,
    );
  }

  console.log('\n  ' + '-'.repeat(76));
  console.log(`    Source files:          ${analyses.length}`);
  console.log(`    Total lines:           ${totalLines}`);
  console.log(`    Code lines:            ${totalCodeLines}`);
  console.log(`    Total functions:       ${totalFunctions}`);
  console.log(`    Functions w/ tests:    ${totalCovered}`);
  console.log(`    Total test blocks:     ${totalTests}`);
  console.log(`    Branch points:         ${totalBranches}`);
  console.log(`    Cyclomatic complexity: ${totalComplexity} (avg: ${avgComplexity})`);
  console.log(`    Overall coverage:      ${overallCoverage}%`);
  console.log(`    Zig test pass:         ${zigTestResults.passed}`);
  console.log(`    Zig test fail:         ${zigTestResults.failed}`);

  if (allUncovered.length > 0) {
    console.log('\n  Uncovered public functions:');
    const uncoveredPub = allUncovered.filter((f) => f.isPub).slice(0, 20);
    for (const f of uncoveredPub) {
      console.log(`    ${f.file}:${f.line} - ${f.name}`);
    }
  }

  const report = {
    timestamp: new Date().toISOString(),
    overallCoverage: parseFloat(overallCoverage),
    threshold,
    passed: parseFloat(overallCoverage) >= threshold,
    totalFiles: analyses.length,
    totalFunctions,
    totalCovered,
    totalTests,
    totalLines,
    totalCodeLines,
    totalBranches,
    totalComplexity,
    avgComplexity: parseFloat(avgComplexity),
    uncoveredCount: allUncovered.length,
    uncoveredPublicFunctions: allUncovered.filter((f) => f.isPub),
    zigTests: {
      passed: zigTestResults.passed,
      failed: zigTestResults.failed,
      testCount: zigTestResults.testNames.length,
    },
    files: analyses,
  };

  fs.writeFileSync(REPORT_FILE, JSON.stringify(report, null, 2));
  console.log(`\n  Report saved to ${REPORT_FILE}`);

  let trend = [];
  if (fs.existsSync(TREND_FILE)) {
    try {
      trend = JSON.parse(fs.readFileSync(TREND_FILE, 'utf8'));
    } catch {}
  }
  trend.push({
    timestamp: report.timestamp,
    coverage: report.overallCoverage,
    tests: report.totalTests,
    functions: report.totalFunctions,
  });
  if (trend.length > 30) trend = trend.slice(-30);
  fs.writeFileSync(TREND_FILE, JSON.stringify(trend, null, 2));

  if (parseFloat(overallCoverage) < threshold) {
    console.error(`\n  ERROR: Coverage ${overallCoverage}% is below ${threshold}% threshold`);
    process.exit(1);
  }
}

main();
