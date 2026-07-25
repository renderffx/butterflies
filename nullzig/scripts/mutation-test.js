#!/usr/bin/env bun

/**
 * Butterflies Enhanced Mutation Testing Tool
 *
 * Advanced mutation operators:
 *  - Arithmetic: + -> -, * -> /, % -> +
 *  - Comparison: == -> !=, < -> >=, etc.
 *  - Boundary: off-by-one
 *  - Logic: && -> ||, ! removal, || -> &&
 *  - Constant: 0 -> 1, 1 -> 0, number negation
 *  - Return: value -> 0, value -> defaultValue
 *  - Early return: add return
 *  - Null safety: ? -> unwrap
 */

const fs = require('fs');
const path = require('path');
const { execSync } = require('child_process');

const SRC_DIR = path.join(__dirname, '..', 'src');
const REPORT_DIR = path.join(__dirname, '..', 'test-results', 'mutation');
const REPORT_FILE = path.join(REPORT_DIR, 'mutation-report.json');

const MUTATION_OPERATORS = [
  {
    name: 'arithmetic_replace',
    regex: /([a-zA-Z_]\w*)\s*([+\-*\/%])\s*(\d+)/g,
    mutate: (match, op1, operator, op2) => {
      const ops = { '+': '-', '-': '+', '*': '/', '/': '*', '%': '+' };
      return `${op1} ${ops[operator] || operator} ${op2}`;
    },
  },
  {
    name: 'comparison_invert',
    regex: /(==|!=|<=|>=|<|>)/g,
    mutate: (match, op) => {
      const ops = { '==': '!=', '!=': '==', '<=': '>', '>=': '<', '<': '>=', '>': '<=' };
      return ops[op] || op;
    },
  },
  {
    name: 'constant_zero_to_one',
    regex: /\b(0)\b/g,
    mutate: () => '1',
  },
  {
    name: 'constant_one_to_zero',
    regex: /\b(1)\b(?!\.\d)/g,
    mutate: () => '0',
  },
  {
    name: 'negation_removal',
    regex: /!\s*([a-zA-Z_]\w*)/g,
    mutate: (match, varName) => varName,
  },
  {
    name: 'logical_and_to_or',
    regex: /(\w+)\s*&&\s*(\w+)/g,
    mutate: (match, a, b) => `${a} || ${b}`,
  },
  {
    name: 'logical_or_to_and',
    regex: /(\w+)\s*\|\|\s*(\w+)/g,
    mutate: (match, a, b) => `${a} && ${b}`,
  },
  {
    name: 'return_value_to_zero',
    regex: /return\s+(\w+(?:\.\w+)*(?:\([^)]*\))?)\s*;/g,
    mutate: (match, val) => `return 0;`,
  },
  {
    name: 'off_by_one_increment',
    regex: /(\w+)\s*\+\s*1/g,
    mutate: (match, varName) => `${varName} + 2`,
  },
  {
    name: 'off_by_one_decrement',
    regex: /(\w+)\s*-\s*1/g,
    mutate: (match, varName) => `${varName} - 2`,
  },
  {
    name: 'less_than_to_equal',
    regex: /<\s*(\d+)/g,
    mutate: (match, num) => `== ${num}`,
  },
  {
    name: 'greater_than_to_equal',
    regex: />\s*(\d+)/g,
    mutate: (match, num) => `== ${num}`,
  },
];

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

function generateMutants(filePath) {
  const content = fs.readFileSync(filePath, 'utf8');
  const lines = content.split('\n');
  const mutants = [];
  let mutantId = 0;

  for (const operator of MUTATION_OPERATORS) {
    for (let i = 0; i < lines.length; i++) {
      const line = lines[i];
      if (line.trim().startsWith('//') || line.trim().startsWith('///')) continue;
      if (line.includes('test ')) continue;

      let match;
      const regex = new RegExp(operator.regex.source, operator.regex.flags);
      while ((match = regex.exec(line)) !== null) {
        const original = match[0];
        const mutated = operator.mutate(...match);
        if (mutated !== original && mutated.length > 0) {
          mutants.push({
            id: mutantId++,
            file: filePath,
            line: i + 1,
            operator: operator.name,
            original,
            mutated,
            originalLine: line,
            mutatedLine:
              line.substring(0, match.index) +
              mutated +
              line.substring(match.index + original.length),
          });
        }
      }
    }
  }

  return mutants;
}

function runTests() {
  try {
    execSync('zig build test', { cwd: path.join(__dirname, '..'), stdio: 'pipe', timeout: 60000 });
    return true;
  } catch {
    return false;
  }
}

function applyMutant(filePath, mutant) {
  const content = fs.readFileSync(filePath, 'utf8');
  const lines = content.split('\n');
  lines[mutant.line - 1] = mutant.mutatedLine;
  fs.writeFileSync(filePath, lines.join('\n'), 'utf8');
}

function restoreMutant(filePath, mutant) {
  const content = fs.readFileSync(filePath, 'utf8');
  const lines = content.split('\n');
  lines[mutant.line - 1] = mutant.originalLine;
  fs.writeFileSync(filePath, lines.join('\n'), 'utf8');
}

function main() {
  const args = process.argv.slice(2);
  const maxMutants = parseInt(args.find((a) => a.startsWith('--max='))?.split('=')[1] || '50');
  const dryRun = args.includes('--dry-run');

  console.log('');
  console.log('  Butterflies Enhanced Mutation Testing');
  console.log('  ' + '='.repeat(60));
  console.log(`  Max mutants: ${maxMutants}`);
  console.log(`  Mode: ${dryRun ? 'DRY RUN (report only)' : 'LIVE (apply and test)'}`);
  console.log(`  Operators: ${MUTATION_OPERATORS.length}`);
  console.log('');

  if (!fs.existsSync(REPORT_DIR)) {
    fs.mkdirSync(REPORT_DIR, { recursive: true });
  }

  const zigFiles = findZigFiles(SRC_DIR);
  console.log(`  Scanning ${zigFiles.length} Zig files...\n`);

  let allMutants = [];
  for (const file of zigFiles) {
    const mutants = generateMutants(file);
    allMutants.push(...mutants);
  }

  console.log(`  Generated ${allMutants.length} potential mutants\n`);

  allMutants = allMutants.slice(0, maxMutants);
  console.log(`  Testing ${allMutants.length} mutants...\n`);

  let killed = 0;
  let survived = 0;
  const results = [];
  const operatorStats = {};

  for (const mutant of allMutants) {
    const relPath = path.relative(path.join(__dirname, '..'), mutant.file);
    process.stdout.write(
      `    Mutant #${String(mutant.id).padStart(3, '0')} [${relPath}:${mutant.line}] ${mutant.operator}: ${mutant.original} -> ${mutant.mutated} ... `,
    );

    if (!operatorStats[mutant.operator]) {
      operatorStats[mutant.operator] = { total: 0, killed: 0, survived: 0 };
    }
    operatorStats[mutant.operator].total++;

    if (dryRun) {
      console.log('SKIPPED (dry run)');
      results.push({ ...mutant, status: 'skipped' });
      continue;
    }

    applyMutant(mutant.file, mutant);
    const testsPass = runTests();
    restoreMutant(mutant.file, mutant);

    if (!testsPass) {
      console.log('KILLED');
      killed++;
      operatorStats[mutant.operator].killed++;
      results.push({ ...mutant, status: 'killed' });
    } else {
      console.log('SURVIVED');
      survived++;
      operatorStats[mutant.operator].survived++;
      results.push({ ...mutant, status: 'survived' });
    }
  }

  const mutationScore =
    allMutants.length > 0 ? ((killed / allMutants.length) * 100).toFixed(1) : '100.0';

  console.log('\n  ' + '='.repeat(60));
  console.log('  Mutation Testing Results');
  console.log('  ' + '-'.repeat(60));
  console.log(`  Total mutants:   ${allMutants.length}`);
  console.log(`  Killed:          ${killed}`);
  console.log(`  Survived:        ${survived}`);
  console.log(`  Score:           ${mutationScore}%`);
  console.log('');

  console.log('  Operator Breakdown:');
  for (const [op, stats] of Object.entries(operatorStats)) {
    const score = stats.total > 0 ? ((stats.killed / stats.total) * 100).toFixed(0) : '100';
    console.log(
      `    ${op.padEnd(25)} ${String(stats.killed).padStart(3)}/${String(stats.total).padStart(3)} killed (${score}%)`,
    );
  }

  const survivedMutants = results.filter((r) => r.status === 'survived');
  if (survivedMutants.length > 0) {
    console.log('\n  Survived Mutants (weaker tests):');
    for (const m of survivedMutants.slice(0, 10)) {
      const relPath = path.relative(path.join(__dirname, '..'), m.file);
      console.log(`    ${relPath}:${m.line} - ${m.operator}: ${m.original} -> ${m.mutated}`);
    }
  }

  const report = {
    timestamp: new Date().toISOString(),
    totalMutants: allMutants.length,
    killed,
    survived,
    score: parseFloat(mutationScore),
    operatorStats,
    survivedMutants: survivedMutants.map((m) => ({
      file: path.relative(path.join(__dirname, '..'), m.file),
      line: m.line,
      operator: m.operator,
      original: m.original,
      mutated: m.mutated,
    })),
    results,
  };

  fs.writeFileSync(REPORT_FILE, JSON.stringify(report, null, 2));
  console.log(`\n  Report saved to ${REPORT_FILE}`);

  if (!dryRun && parseFloat(mutationScore) < 80) {
    console.error(`\n  ERROR: Mutation score ${mutationScore}% is below 80% threshold`);
    process.exit(1);
  }
}

main();
