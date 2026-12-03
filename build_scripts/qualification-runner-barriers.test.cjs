/*
 * Project: Unfathomably qualification tooling
 * File: qualification-runner-barriers.test.cjs
 * Purpose: Exercise bounded source hashing and exact refusal evidence.
 * Responsibilities: Small filesystem fixtures and real, isolated Node children.
 * Does not start application services, contact peers or qualify production.
 * SPDX-License-Identifier: AGPL-3.0-only
 */
'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const os = require('node:os');
const { sourceIdentity, validatePlan, checkEvidence, runPlan } = require('./qualification-runner.cjs');

const PHASES = ['source-pins', 'format-preflight', 'database-start', 'tests'];
const POSTCONDITIONS = { sourceUnchanged: true, databaseStopped: true, ownedProcesses: 0 };

function fixture(t) {
  const parent = fs.realpathSync(os.tmpdir());
  const root = fs.mkdtempSync(path.join(parent, 'unfathomably-runner-barriers-'));
  const source = path.join(root, 'source');
  fs.mkdirSync(source);
  t.after(() => {
    const actual = fs.realpathSync(root);
    if (path.dirname(actual) !== parent ||
        !path.basename(actual).startsWith('unfathomably-runner-barriers-')) {
      throw new Error('Refusing cleanup outside the owned test directory');
    }
    fs.rmSync(actual, { recursive: true });
  });
  return { root, source, state: path.join(root, 'receipts') };
}

function put(root, name, text) {
  const file = path.join(root, name);
  fs.mkdirSync(path.dirname(file), { recursive: true });
  fs.writeFileSync(file, text);
  return file;
}

function job(files = ['probe.cjs'], extra = {}) {
  return {
    id: 'barrier', root: 'be', kind: 'check',
    inputs: files.map(file => ({ root: 'be', path: file })),
    needs: [], profiles: ['barriers'], timeoutMs: 5000,
    command: ['@node', 'probe.cjs'], checks: [{ type: 'exit' }],
    ...extra,
  };
}

function plan(source, jobs) {
  return { schema: 1, roots: { be: source }, jobs };
}

function refusalCheck(extra = {}) {
  return {
    type: 'refusal', artifact: 'phases.json', exitCode: 1,
    failedPhase: 'format-preflight', phases: [...PHASES],
    postconditions: { ...POSTCONDITIONS }, ...extra,
  };
}

function refusalJob(extra = {}) {
  return job(['probe.cjs'], {
    expectedExitCode: 1, reports: ['phases.json'],
    stdoutArtifact: 'phases.json', checks: [refusalCheck()], ...extra,
  });
}

function report() {
  return {
    schema: 1,
    phases: PHASES.map((id, index) => ({
      id, status: index === 0 ? 'passed' : index === 1 ? 'failed' : 'not_run',
      ...(index < 2 ? { code: index === 1 ? 1 : 0 } : {}),
    })),
    postconditions: { ...POSTCONDITIONS },
  };
}

function processResult(extra = {}) {
  return { code: 1, signal: null, timedOut: false, ...extra };
}

function evidence(t, value = report(), check = refusalCheck(), result = processResult()) {
  const owned = fixture(t);
  put(owned.root, 'phases.json', JSON.stringify(value));
  checkEvidence(check, owned.root, result);
}

function child(value = report(), code = 1, prefix = '') {
  return prefix + 'console.log(' + JSON.stringify(JSON.stringify(value)) +
    '); process.exitCode = ' + code + ';\n';
}

function identity(source, files, sourceBudget) {
  return sourceIdentity(job(files, sourceBudget ? { sourceBudget } : {}), { be: source });
}

test('source identity deduplicates repeated files', t => {
  const owned = fixture(t);
  put(owned.source, 'input.txt', 'abc');
  assert.equal(identity(owned.source, ['input.txt']),
    identity(owned.source, ['input.txt', './input.txt', 'input.txt'], { files: 1 }));
});

test('source identity changes with input bytes', t => {
  const owned = fixture(t);
  put(owned.source, 'input.txt', 'abc');
  const before = identity(owned.source, ['input.txt']);
  put(owned.source, 'input.txt', 'abd');
  assert.notEqual(identity(owned.source, ['input.txt']), before);
});

test('source input at the per-file limit is accepted', t => {
  const owned = fixture(t);
  put(owned.source, 'input.txt', 'abc');
  assert.match(identity(owned.source, ['input.txt'], { fileBytes: 3, totalBytes: 3 }), /^[a-f0-9]{64}$/);
});

test('oversized individual source inputs are refused', t => {
  const owned = fixture(t);
  put(owned.source, 'input.txt', 'abc');
  assert.throws(() => identity(owned.source, ['input.txt'], { fileBytes: 2 }), /byte bound/);
});

test('aggregate source bytes are bounded', t => {
  const owned = fixture(t);
  put(owned.source, 'one.txt', 'ab');
  put(owned.source, 'two.txt', 'cd');
  assert.throws(() => identity(owned.source, ['one.txt', 'two.txt'], { totalBytes: 3 }), /byte bound/);
});

test('source file count is bounded', t => {
  const owned = fixture(t);
  put(owned.source, 'one.txt', 'a');
  put(owned.source, 'two.txt', 'b');
  assert.throws(() => identity(owned.source, ['one.txt', 'two.txt'], { files: 1 }), /file count bound/);
});

test('directory traversal depth is bounded', t => {
  const owned = fixture(t);
  put(owned.source, 'nest/deep/input.txt', 'a');
  assert.throws(() => identity(owned.source, ['nest'], { depth: 1 }), /depth bound/);
});

test('empty source files are accepted at an exhausted byte budget', t => {
  const owned = fixture(t);
  put(owned.source, 'one.txt', 'a');
  put(owned.source, 'empty.txt', '');
  assert.match(identity(owned.source, ['one.txt', 'empty.txt'], { totalBytes: 1 }), /^[a-f0-9]{64}$/);
});

test('source budgets cannot raise global bounds', () => {
  for (const sourceBudget of [{ files: 4097 }, { fileBytes: 8 * 1024 * 1024 + 1 },
    { totalBytes: 64 * 1024 * 1024 + 1 }, { depth: 65 }]) {
    assert.throws(() => validatePlan(plan('.', [job(['input.txt'], { sourceBudget })])), { message: /^Source budgets/ });
  }
});

test('invalid source budgets fail before execution', () => {
  for (const sourceBudget of [null, [], { files: 0 }, { files: 1.5 }, { typo: 1 }]) {
    assert.throws(() => validatePlan(plan('.', [job(['input.txt'], { sourceBudget })])), /Source budgets/);
  }
});

test('nonzero exit expectations require refusal evidence', () => {
  assert.throws(() => validatePlan(plan('.', [job(undefined, { expectedExitCode: 1 })])), /refusal evidence/);
});

test('test jobs cannot claim intentional refusal', () => {
  assert.throws(() => validatePlan(plan('.', [refusalJob({ kind: 'test' })])), /refusal evidence/);
});

test('refusal exit expectations must agree', () => {
  assert.throws(() => validatePlan(plan('.', [refusalJob({ expectedExitCode: 2 })])), /refusal evidence/);
});

test('out-of-range refusal exit codes are rejected', () => {
  for (const exitCode of [0, -1, 256, 1.5]) {
    assert.throws(() => validatePlan(plan('.', [refusalJob({ checks: [refusalCheck({ exitCode })] })])), /exit code/);
  }
});

test('refusal phase declarations must be unique and ordered', () => {
  for (const phases of [[], ['source-pins', 'source-pins'], ['source-pins'], ['bad phase']]) {
    assert.throws(() => validatePlan(plan('.', [refusalJob({ checks: [refusalCheck({ phases })] })])), /phase order/);
  }
});

test('refusal postconditions must be explicit', () => {
  for (const postconditions of [{}, null, [], { sourceUnchanged: 'yes' }]) {
    assert.throws(() => validatePlan(plan('.', [refusalJob({ checks: [refusalCheck({ postconditions })] })])), /postconditions/);
  }
});

test('an exact intended refusal passes evidence checks', t => {
  evidence(t);
});

test('an earlier unrelated failure cannot pass a refusal', t => {
  const value = report();
  value.phases[0] = { id: PHASES[0], status: 'failed', code: 1 };
  value.phases[1] = { id: PHASES[1], status: 'not_run' };
  evidence(t, value, refusalCheck({ failedPhase: PHASES[0] }));
  assert.throws(() => evidence(t, value), /declared phase/);
});

test('a second failed phase cannot pass a refusal', t => {
  const value = report();
  value.phases[2] = { id: PHASES[2], status: 'failed', code: 1 };
  assert.throws(() => evidence(t, value), /declared phase/);
});

test('work after the refusal cannot be reported as not run', t => {
  for (const extra of [{ code: 0 }, { startedAt: '2026-10-08T00:00:00Z' },
    { finishedAt: '2026-10-08T00:00:01Z' }]) {
    const value = report();
    Object.assign(value.phases[2], extra);
    assert.throws(() => evidence(t, value), /declared phase/);
  }
});

test('missing reordered or extra phases are refused', t => {
  const missing = report();
  missing.phases.pop();
  const reordered = report();
  reordered.phases.reverse();
  const extra = report();
  extra.phases.push({ id: 'extra', status: 'not_run' });
  for (const value of [missing, reordered, extra]) {
    assert.throws(() => evidence(t, value), /refusal evidence|declared phase/);
  }
});

test('unexpected process exit codes are refused', t => {
  assert.throws(() => evidence(t, report(), refusalCheck(), processResult({ code: 2 })), /refusal evidence/);
});

test('timeouts signals and process errors cannot pass refusal', t => {
  for (const extra of [{ timedOut: true }, { signal: 'SIGTERM' }, { error: 'missing tool' }]) {
    assert.throws(() => evidence(t, report(), refusalCheck(), processResult(extra)), /refusal evidence/);
  }
});

test('failed-phase exit status must match the process', t => {
  const value = report();
  value.phases[1].code = 2;
  assert.throws(() => evidence(t, value), /declared phase/);
});

test('missing mismatched or extra postconditions are refused', t => {
  for (const postconditions of [{}, { ...POSTCONDITIONS, databaseStopped: false },
    { ...POSTCONDITIONS, extra: true }]) {
    const value = report();
    value.postconditions = postconditions;
    assert.throws(() => evidence(t, value), /postconditions/);
  }
});

test('intentional refusal runs with before and after source identities', async t => {
  const owned = fixture(t);
  put(owned.source, 'probe.cjs', child());
  const result = await runPlan(plan(owned.source, [refusalJob()]),
    { profile: 'barriers', state: owned.state });
  assert.equal(result.passed, true);
  assert.equal(result.results[0].process.code, 1);
  assert.equal(result.results[0].input, result.results[0].inputAfter);
  assert.equal(result.releaseReady, false);
});

test('unexpected failures retain their stage and block dependent jobs', async t => {
  const owned = fixture(t);
  put(owned.source, 'probe.cjs', 'process.exitCode = 1;\n');
  put(owned.source, 'dependent.cjs', 'throw new Error("This child must not run");\n');
  const dependent = job(['dependent.cjs'], {
    id: 'dependent', needs: ['barrier'], command: ['@node', 'dependent.cjs'],
  });
  const result = await runPlan(plan(owned.source, [refusalJob(), dependent]),
    { profile: 'barriers', state: owned.state });
  assert.equal(result.passed, false);
  assert.equal(result.results[0].failureStage, 'evidence');
  assert.equal(result.results[0].input, result.results[0].inputAfter);
  assert.equal(result.results[1].status, 'blocked');
  assert.deepEqual(result.results[1].blockedBy, ['barrier']);
});

test('successful exit cannot masquerade as expected refusal', async t => {
  const owned = fixture(t);
  put(owned.source, 'probe.cjs', child(report(), 0));
  const result = await runPlan(plan(owned.source, [refusalJob()]),
    { profile: 'barriers', state: owned.state });
  assert.equal(result.passed, false);
  assert.equal(result.results[0].failureStage, 'process');
});

test('source mutation is detected even when a child exits unsuccessfully', async t => {
  const owned = fixture(t);
  const prefix = 'require("node:fs").appendFileSync(__filename, ' + JSON.stringify('\n// changed\n') + '); ';
  put(owned.source, 'probe.cjs', child(report(), 1, prefix));
  const result = await runPlan(plan(owned.source, [refusalJob()]),
    { profile: 'barriers', state: owned.state });
  assert.equal(result.passed, false);
  assert.equal(result.results[0].failureStage, 'source-after');
  assert.notEqual(result.results[0].input, result.results[0].inputAfter);
  assert.match(result.results[0].reason, /Source changed/);
});

test('source budgets are enforced before a tool probe can start', async t => {
  const owned = fixture(t);
  const marker = path.join(owned.root, 'probe-started');
  put(owned.source, 'probe.cjs', child());
  const toolProbe = ['@node', '-e', 'require("node:fs").writeFileSync(' +
    JSON.stringify(marker) + ', "unexpected")'];
  const result = await runPlan(plan(owned.source, [refusalJob({
    toolProbe, sourceBudget: { fileBytes: 1, totalBytes: 1 },
  })]), { profile: 'barriers', state: owned.state });
  assert.equal(result.passed, false);
  assert.equal(result.results[0].failureStage, 'source-before');
  assert.equal(fs.existsSync(marker), false);
});

async function countedRun(t, tamper) {
  const owned = fixture(t);
  const counter = path.join(owned.root, 'child-count.txt');
  const prefix = 'const fs = require("node:fs"); const counter = ' + JSON.stringify(counter) +
    '; fs.writeFileSync(counter, String(fs.existsSync(counter) ? Number(fs.readFileSync(counter, "utf8")) + 1 : 1)); ';
  put(owned.source, 'probe.cjs', child(report(), 1, prefix));
  const input = plan(owned.source, [refusalJob()]);
  const options = { profile: 'barriers', state: owned.state };
  const first = await runPlan(input, options);
  assert.equal(first.passed, true);
  if (tamper) {
    const jobRoot = path.join(owned.state, 'barrier');
    const generation = fs.readdirSync(jobRoot).find(name => name.startsWith(first.results[0].key + '-'));
    assert.ok(generation);
    fs.writeFileSync(path.join(jobRoot, generation, 'phases.json'), '{}\n');
  }
  const second = await runPlan(input, options);
  assert.equal(second.passed, true);
  assert.equal(second.results[0].reused, !tamper);
  assert.equal(Number(fs.readFileSync(counter, 'utf8')), tamper ? 2 : 1);
}

test('unchanged refusal evidence is reused without another child run', async t => {
  await countedRun(t, false);
});

test('tampered refusal evidence is rerun rather than accepted', async t => {
  await countedRun(t, true);
});

/* end of qualification-runner-barriers.test.cjs */
