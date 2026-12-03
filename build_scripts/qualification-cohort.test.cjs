/*
 * Project: Unfathomably qualification tooling
 * File: qualification-cohort.test.cjs
 * Purpose: Prove cohort safety and real single-runtime execution.
 * Responsibilities: Compatibility, coverage, source guards and honest attribution.
 * Does not test federation behavior or replace application/release qualification.
 */
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { assemblePlan, verifyBundle, verifySourcePins, runBundle, parseArguments, main } = require('./qualification-cohort.cjs');

const sha = text => crypto.createHash('sha256').update(text).digest('hex');
const pin = (file, digest = sha(file)) => ({ root: 'be', path: file, SHA256: digest });

function job(id, file = 'test/' + id + '.exs') {
  return { id, kind: 'test', root: 'be', profiles: ['focused'], needs: [],
    command: ['@node', 'run.cjs'], env: { SELECTED_FILES: JSON.stringify([file]) },
    inputs: [{ root: 'be', path: file }], checks: [{ type: 'cases', artifact: 'cases.json',
      minTests: 1, requiredCases: [id + ':contract'], requiredFiles: [file], exactCases: true }],
    reports: ['cases.json'], stdoutArtifact: 'cases.json', timeoutMs: 1000, cache: false,
    batch: { family: 'native-endpoints', independent: true, mode: 'env-files',
      fileEnv: 'SELECTED_FILES', files: [file], pins: [pin(file)] } };
}

function plan(...jobs) {
  return { schema: 1, roots: { be: process.cwd(), fe: os.tmpdir() }, jobs, releaseJobs: [] };
}

function together(first = job('first'), second = job('second')) {
  return assemblePlan(plan(first, second));
}

function fixture(t) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'unfathomably-cohort-'));
  const source = path.join(root, 'source');
  const state = path.join(root, 'state');
  fs.mkdirSync(source);
  t.after(() => {
    const resolved = fs.realpathSync(root);
    const relative = path.relative(os.tmpdir(), resolved);
    if (!relative.startsWith('unfathomably-cohort-') || relative.includes(path.sep) || path.isAbsolute(relative)) {
      throw new Error('Refusing fixture cleanup outside its owned temporary root');
    }
    fs.rmSync(resolved, { recursive: true });
  });
  return { root, source, state };
}

function wirePlan(t, badReport = false) {
  const f = fixture(t);
  const helper = [
    '/* Owned qualification fixture: report exact selected input contracts. */',
    "'use strict';",
    "const fs = require('node:fs');",
    "fs.appendFileSync('starts.txt', 'started\\n');",
    "const files = JSON.parse(process.env.SELECTED_FILES);",
    "const cases = files.map(file => ({ id: file + ':contract', status: 'passed' }));",
    badReport ? 'cases.pop();' : '',
    "console.log(JSON.stringify({ schema: 1, cases, inventory: files.map(file => ({ id: file + ':contract', file, selected: true })) }));",
    '/* end of run.cjs */',
  ].join('\n');
  fs.writeFileSync(path.join(f.source, 'run.cjs'), helper);
  const jobs = ['first', 'second'].map(id => {
    const file = id + '.exs';
    fs.writeFileSync(path.join(f.source, file), id);
    const item = job(id, file);
    item.checks[0].requiredCases = [file + ':contract'];
    item.inputs.push({ root: 'be', path: 'run.cjs' });
    item.batch.pins = [pin(file, sha(id)), pin('run.cjs', sha(helper))];
    return item;
  });
  const p = { ...plan(...jobs), roots: { be: f.source } };
  return { ...f, bundle: assemblePlan(p), plan: p };
}

test('cohorts merge independent environment-file jobs', () => {
  const bundle = together();
  assert.equal(bundle.plan.jobs.length, 1);
  assert.deepEqual(JSON.parse(bundle.plan.jobs[0].env.SELECTED_FILES), ['test/first.exs', 'test/second.exs']);
  assert.deepEqual(bundle.plan.jobs[0].checks[0].requiredCases, ['first:contract', 'second:contract']);
  assert.equal(bundle.stats.processesSaved, 1);
});

test('cohorts deduplicate repeated file and case requirements', () => {
  const second = job('second', 'test/first.exs');
  second.checks[0].requiredCases = ['first:contract'];
  const bundle = together(job('first'), second);
  assert.equal(bundle.stats.requestedCaseSlots, 2);
  assert.equal(bundle.stats.executedCaseSlots, 1);
  assert.equal(bundle.stats.repeatedCaseSlotsSaved, 1);
  assert.equal(bundle.coverage.length, 2);
});

test('cohorts preserve the original input plan', () => {
  const p = plan(job('first'), job('second'));
  const before = JSON.stringify(p);
  assemblePlan(p);
  assert.equal(JSON.stringify(p), before);
});

test('cohorts keep different families separate', () => {
  const second = job('second'); second.batch.family = 'other';
  assert.equal(together(job('first'), second).plan.jobs.length, 2);
});

test('cohorts keep different command launchers separate', () => {
  const second = job('second'); second.command[1] = 'other.cjs';
  assert.equal(together(job('first'), second).plan.jobs.length, 2);
});

test('cohorts keep different environment policies separate', () => {
  const second = job('second'); second.env.PRIVACY_POLICY = 'strict';
  assert.equal(together(job('first'), second).plan.jobs.length, 2);
});

test('cohorts keep different command roots separate', () => {
  const second = job('second'); second.root = 'fe';
  second.inputs[0].root = 'fe'; second.batch.pins[0].root = 'fe';
  assert.equal(together(job('first'), second).plan.jobs.length, 2);
});

test('cohorts keep different profiles separate', () => {
  const second = job('second'); second.profiles = ['release'];
  assert.equal(together(job('first'), second).plan.jobs.length, 2);
});

test('cohorts keep different prerequisites separate', () => {
  const first = job('first'); const second = job('second'); second.needs = ['first'];
  const bundle = together(first, second);
  assert.equal(bundle.plan.jobs.length, 2);
  assert.deepEqual(bundle.plan.jobs.find(item => item.id === 'second').needs, ['first']);
});

test('cohorts keep different tool probes separate', () => {
  const second = job('second'); second.toolProbe = ['@node', '--version'];
  assert.equal(together(job('first'), second).plan.jobs.length, 2);
});

test('cohorts keep different environment identity keys separate', () => {
  const second = job('second'); second.envKeys = ['PATH'];
  assert.equal(together(job('first'), second).plan.jobs.length, 2);
});

test('cohorts keep different evidence reuse policies separate', () => {
  const second = job('second'); second.cache = true;
  assert.equal(together(job('first'), second).plan.jobs.length, 2);
});

test('cohorts accept explicit current source identities', () => {
  const first = job('first');
  first.batch.pins[0].CurrentSHA256 = first.batch.pins[0].SHA256;
  delete first.batch.pins[0].SHA256;
  assert.equal(together(first).pins.find(item => item.path === 'test/first.exs').SHA256, sha('test/first.exs'));
});

test('cohorts reject conflicting shared source versions', () => {
  const second = job('second', 'test/first.exs');
  second.checks[0].requiredCases = ['first:contract'];
  second.batch.pins[0].SHA256 = sha('different');
  assert.throws(() => together(job('first'), second), /Conflicting source versions/);
});

test('cohorts reject before-only source identities', () => {
  const first = job('first'); first.batch.pins[0].BeforeSHA256 = first.batch.pins[0].SHA256;
  delete first.batch.pins[0].SHA256;
  assert.throws(() => together(first), /unambiguous/);
});

test('cohorts reject ambiguous current hash aliases', () => {
  const first = job('first'); first.batch.pins[0].CurrentSHA256 = sha('different');
  assert.throws(() => together(first), /unambiguous/);
});

test('cohorts reject unpinned support inputs', () => {
  const first = job('first'); first.inputs.push({ root: 'be', path: 'support.ex' });
  assert.throws(() => together(first), /Unpinned batch input/);
});

test('cohorts reject undeclared selected files', () => {
  const first = job('first'); first.inputs[0].path = 'other.exs'; first.batch.pins = [pin('other.exs')];
  assert.throws(() => together(first), /not a pinned command-root input/);
});

test('cohorts reject unmaterialized inventories', () => {
  const first = job('first'); first.checks[0].inventory = { root: 'be', path: 'inventory.json', suite: 'native' };
  assert.throws(() => together(first), /resolved before batching/);
});

test('cohorts reject non-exact case contracts', () => {
  const first = job('first'); first.checks[0].exactCases = false;
  assert.throws(() => together(first), /exact structured coverage/);
});

test('cohorts reject exit-only test evidence', () => {
  const first = job('first'); first.checks = [{ type: 'exit' }];
  assert.throws(() => together(first), /structured results|structured coverage/);
});

test('cohorts never merge browser observation windows', () => {
  const first = job('first'); first.checks[0].type = 'browser';
  assert.throws(() => together(first), /exact structured coverage/);
});

test('cohorts reject source path traversal', () => {
  const first = job('first'); first.batch.files = ['../outside.exs'];
  assert.throws(() => together(first), /literal source-file path/);
});

test('cohorts reject option-shaped file arguments', () => {
  const first = job('first'); first.batch.files = ['--require'];
  assert.throws(() => together(first), /literal source-file path/);
});

test('cohorts reject mismatched environment file selection', () => {
  const first = job('first'); first.env.SELECTED_FILES = '[]';
  assert.throws(() => together(first), /declared files disagree/);
});

test('cohorts merge literal argument-file jobs', () => {
  const jobs = ['first', 'second'].map(id => {
    const item = job(id);
    item.command = ['@node', '--test', ...item.batch.files];
    item.batch.mode = 'argv-files'; delete item.batch.fileEnv;
    item.env = {}; item.checks = [{ type: 'tap', requiredCases: [id + ':contract'], minTests: 1, exactCases: true }];
    return item;
  });
  const bundle = assemblePlan(plan(...jobs));
  assert.deepEqual(bundle.plan.jobs[0].command, ['@node', '--test', 'test/first.exs', 'test/second.exs']);
});

test('cohorts reject commands without an exact file suffix', () => {
  const first = job('first'); first.batch.mode = 'argv-files'; delete first.batch.fileEnv;
  assert.throws(() => together(first), /exact declared file list/);
});

test('cohorts reject case collisions across different file owners', () => {
  const second = job('second'); second.checks[0].requiredCases = ['first:contract'];
  assert.throws(() => together(job('first'), second), /different file ownership/);
});

test('cohorts reject excessive combined runtime budgets', () => {
  const first = job('first'); const second = job('second');
  first.timeoutMs = second.timeoutMs = 12 * 60 * 60 * 1000;
  assert.throws(() => together(first, second), /runtime budget/);
});

test('cohorts preserve blocked release requirements', () => {
  const blocked = { ...job('stock-matrix'), kind: 'external', command: null, reason: 'not configured' };
  delete blocked.batch;
  const p = plan(job('first'), job('second'), blocked); p.releaseJobs = ['first', 'second', 'stock-matrix'];
  const bundle = assemblePlan(p);
  assert.equal(bundle.plan.releaseJobs.length, 2);
  assert.equal(bundle.plan.jobs.find(item => item.id === 'stock-matrix').command, null);
  assert.equal(bundle.overallGoalComplete, false);
});

test('cohorts remap downstream prerequisites without dropping them', () => {
  const downstream = job('release'); delete downstream.batch; downstream.needs = ['first', 'second'];
  const bundle = assemblePlan(plan(job('first'), job('second'), downstream));
  assert.deepEqual(bundle.plan.jobs.find(item => item.id === 'release').needs, [bundle.cohorts[0].id]);
});

test('cohorts reject minimums incompatible with exact case counts', () => {
  const first = job('first'); first.checks[0].minTests = 2;
  assert.throws(() => together(first), /minimum conflicts/);
});

test('cohorts refuse changed source before any child runs', async t => {
  const f = wirePlan(t); fs.writeFileSync(path.join(f.source, 'first.exs'), 'changed');
  await assert.rejects(runBundle(f.bundle, { state: f.state, profile: 'focused' }), /Source pin changed/);
  assert.equal(fs.existsSync(path.join(f.source, 'starts.txt')), false);
});

test('cohorts attribute incomplete evidence to every affected finding', async t => {
  const f = wirePlan(t, true);
  const result = await runBundle(f.bundle, { state: f.state, profile: 'focused' });
  assert.equal(result.passed, false);
  assert.deepEqual(result.cohortCoverage.map(item => item.state), ['failed', 'failed']);
  assert.equal(result.releaseReady, false);
});

test('cohorts execute two contracts in one real child runtime', async t => {
  const f = wirePlan(t);
  const result = await runBundle(f.bundle, { state: f.state, profile: 'focused' });
  assert.equal(result.passed, true);
  assert.equal(fs.readFileSync(path.join(f.source, 'starts.txt'), 'utf8'), 'started\n');
  assert.deepEqual(result.cohortCoverage.map(item => item.state), ['passed', 'passed']);
  assert.ok(result.cohortCoverage.every(item => item.receiptKey && item.sourceIdentity));
  assert.equal(result.releaseReady, false);
  assert.equal(result.overallGoalComplete, false);
});

test('cohorts detect a modified sealed bundle', () => {
  const bundle = together(); bundle.coverage[0].requiredCases = [];
  assert.throws(() => verifyBundle(bundle), /identity changed/);
});

test('cohorts plan through the CLI contract without overwriting artifacts', async t => {
  const f = wirePlan(t);
  const manifest = path.join(f.root, 'manifest.json'); const output = path.join(f.root, 'bundle.json');
  fs.writeFileSync(manifest, JSON.stringify(f.plan));
  const result = await main(['plan', '--manifest', manifest, '--output', output]);
  assert.equal(result.state, 'planned'); assert.equal(result.processesSaved, 1);
  assert.equal(result.overallGoalComplete, false);
  assert.equal(fs.existsSync(path.join(f.source, 'starts.txt')), false);
  await assert.rejects(main(['plan', '--manifest', manifest, '--output', output]), /EEXIST/);
});

test('cohorts refuse planning artifacts inside source trees', async t => {
  const f = wirePlan(t); const manifest = path.join(f.root, 'manifest.json');
  fs.writeFileSync(manifest, JSON.stringify(f.plan));
  await assert.rejects(main(['plan', '--manifest', manifest, '--output', path.join(f.source, 'bundle.json')]), /outside source/);
});

test('cohorts reject malformed and duplicate CLI options', () => {
  for (const args of [
    [], ['other'], ['plan', '--manifest'], ['plan', '--manifest', 'x', '--manifest', 'y'],
    ['plan', '--manifest', 'x', '--output', 'y', '--unknown', 'z'],
    ['run', '--bundle', 'x', '--profile', 'focused'],
  ]) assert.throws(() => parseArguments(args));
});

test('cohorts preserve unbatched job contracts unchanged', () => {
  const untouched = job('unbatched'); delete untouched.batch;
  const bundle = assemblePlan(plan(untouched));
  assert.deepEqual(bundle.plan.jobs, [untouched]);
  assert.equal(bundle.stats.processesSaved, 0);
  verifySourcePins(bundle, {});
});

/* end of qualification-cohort.test.cjs */
