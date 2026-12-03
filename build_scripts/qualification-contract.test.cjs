/*
 * Project: Unfathomably qualification tests
 * File: qualification-contract.test.cjs
 * Purpose: Prove independently registered coverage cannot disappear behind a pass.
 * Responsibilities: Inventory validation, cache invalidation and negative proof.
 * Does not count synthetic browser reports as browser or application HA tests.
 */
'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { validateInventory, contractInputs, resolveContract } = require('./qualification-contract.cjs');
const { checkEvidence, sourceIdentity, ownedPath, runPlan, publicSummary, validatePlan } = require('./qualification-runner.cjs');

function fixture(t) {
  const prefix = path.resolve(os.tmpdir(), 'uf-contract-');
  const directory = fs.mkdtempSync(prefix);
  const root = path.join(directory, 'source');
  fs.mkdirSync(root);
  const inventory = { schema: 1, suites: [{ id: 'sample', type: 'cases',
    cases: ['registered case'], files: ['test/sample.exs'] }] };
  const save = value => fs.writeFileSync(path.join(root, 'inventory.json'), JSON.stringify(value));
  save(inventory);
  const roots = { source: root };
  const check = { type: 'cases', artifact: 'cases.json',
    inventory: { root: 'source', path: 'inventory.json', suite: 'sample' } };
  const report = { schema: 1, cases: [{ id: 'registered case', status: 'passed' }],
    inventory: [{ id: 'registered case', file: 'test/sample.exs', selected: true }] };
  const writeReport = value => fs.writeFileSync(path.join(directory, 'cases.json'), JSON.stringify(value));
  writeReport(report);
  t.after(() => {
    // The exact mkdtemp result is the only recursive cleanup target.
    assert.equal(path.resolve(directory), directory);
    assert.ok(directory.startsWith(prefix));
    assert.equal(fs.lstatSync(directory).isSymbolicLink(), false);
    fs.rmSync(directory, { recursive: true });
  });
  return { directory, root, roots, check, inventory, report, save, writeReport };
}

function pipeline(t) {
  const f = fixture(t);
  const child = [
    "'use strict';",
    "const fs = require('node:fs');",
    "const count = Number(fs.existsSync(process.env.COUNTER) ? fs.readFileSync(process.env.COUNTER, 'utf8') : 0);",
    "fs.writeFileSync(process.env.COUNTER, String(count + 1));",
    "if (process.env.MUTATE) fs.appendFileSync(process.env.INVENTORY, ' ');",
    "fs.writeFileSync(process.argv[2], JSON.stringify({ schema: 1,",
    "  cases: [{ id: 'registered case', status: 'passed' }],",
    "  inventory: [{ id: 'registered case', file: 'test/sample.exs', selected: true }] }));"
  ].join('\n');
  fs.writeFileSync(path.join(f.root, 'child.cjs'), child);
  const job = id => ({ id, root: 'source', kind: 'test', profiles: ['inventory'], needs: [],
    inputs: [{ root: 'source', path: 'child.cjs' }],
    command: ['@node', 'child.cjs', '@report/cases.json'], reports: ['cases.json'],
    checks: [f.check], env: { COUNTER: path.join(f.directory, id + '.count') },
    envKeys: [], timeoutMs: 5000 });
  const plan = { schema: 1, roots: f.roots, jobs: [job('first')], releaseJobs: [] };
  const run = () => runPlan(plan, { state: path.join(f.directory, 'receipts'), profile: 'inventory' });
  const count = id => Number(fs.readFileSync(path.join(f.directory, id + '.count'), 'utf8'));
  return { ...f, job, plan, run, count };
}

test('coverage inventories require at least one suite', () => {
  assert.throws(() => validateInventory({ schema: 1, suites: [] }), /empty/);
});

test('coverage suite identifiers must be unique', () => {
  const suite = { id: 'sample', type: 'cases', cases: ['case'] };
  assert.throws(() => validateInventory({ schema: 1, suites: [suite, suite] }), /duplicate/);
});

test('coverage contracts must match the report evidence type', t => {
  const f = fixture(t);
  assert.throws(() => resolveContract({ ...f.check, type: 'browser' }, f.roots, ownedPath), /wrong evidence type/);
});

test('coverage inventories reject duplicate expected cases', () => {
  assert.throws(() => validateInventory({ schema: 1,
    suites: [{ id: 'sample', type: 'cases', cases: ['case', 'case'] }] }), /Duplicate/);
});

test('coverage inventories reject malformed expected case names', () => {
  assert.throws(() => validateInventory({ schema: 1,
    suites: [{ id: 'sample', type: 'cases', cases: [''] }] }), /Invalid inventory cases/);
});

test('coverage files must have normalized relative paths', () => {
  assert.throws(() => validateInventory({ schema: 1,
    suites: [{ id: 'sample', type: 'cases', cases: ['case'], files: ['../test.exs'] }] }), /relative paths/);
});

test('coverage inventories reject unsupported fields', () => {
  assert.throws(() => validateInventory({ schema: 1,
    suites: [{ id: 'sample', type: 'cases', cases: ['case'], skip: true }] }), /Unknown/);
});

test('browser contracts require authentication duration and backend nodes', () => {
  assert.throws(() => validateInventory({ schema: 1,
    suites: [{ id: 'browser', type: 'browser', routes: ['/'] }] }), /nodes/);
  assert.throws(() => validateInventory({ schema: 1,
    suites: [{ id: 'browser', type: 'browser', routes: ['/'], nodes: ['private'],
      authenticated: true }] }), /observation duration/);
});

test('browser inventory enforces every route and backend node', t => {
  const f = fixture(t);
  f.inventory.suites = [{ id: 'sample', type: 'browser', routes: ['/home'], nodes: ['private'],
    authenticated: true, observationMs: 600000 }];
  f.save(f.inventory);
  const report = { authenticated: true, observationMs: 600000, failures: [], signals: [],
    pages: [{ requestedPath: '/home', failed: false, observedMs: 600000, events: [], startedAt: '2026-10-07T00:00:00Z',
      finishedAt: '2026-10-07T00:10:00Z' }],
    backend: { checked: true, nodes: ['private'], errors: [], warnings: [],
      startedAt: '2026-10-07T00:00:00Z', finishedAt: '2026-10-07T00:10:00Z' } };
  f.writeReport(report);
  const check = { ...f.check, type: 'browser' };
  assert.doesNotThrow(() => checkEvidence(check, f.directory, {}, f.roots));
  report.pages.push({ ...report.pages[0], requestedPath: '/unregistered' });
  f.writeReport(report);
  assert.throws(() => checkEvidence(check, f.directory, {}, f.roots), /unregistered browser/);
  report.pages.pop();
  report.backend.nodes = ['other'];
  f.writeReport(report);
  assert.throws(() => checkEvidence(check, f.directory, {}, f.roots), /unregistered browser/);
});

test('contract case evidence rejects unregistered executed cases', t => {
  const f = fixture(t);
  f.report.cases.push({ id: 'extra', status: 'passed' });
  f.writeReport(f.report);
  assert.throws(() => checkEvidence(f.check, f.directory, {}, f.roots), /Unexpected/);
});

test('required test files cannot be represented only by exclusions', t => {
  const f = fixture(t);
  f.report.inventory.push({ id: 'excluded', file: 'test/required.exs', selected: false, exclusion: 'not selected' });
  f.writeReport(f.report);
  assert.throws(() => checkEvidence({ type: 'cases', artifact: 'cases.json',
    requiredFiles: ['test/required.exs'] }, f.directory, {}), /Required test file/);
});

test('every required inventory file needs an executed case', t => {
  const f = fixture(t);
  f.inventory.suites[0].files.push('test/missing.exs');
  f.save(f.inventory);
  assert.throws(() => checkEvidence(f.check, f.directory, {}, f.roots), /Required test file/);
});

test('coverage manifests are implicit source identity inputs', t => {
  const f = fixture(t);
  fs.writeFileSync(path.join(f.root, 'input.txt'), 'unchanged');
  const job = { inputs: [{ root: 'source', path: 'input.txt' }], checks: [f.check] };
  const before = sourceIdentity(job, f.roots);
  f.inventory.suites[0].cases.push('new scenario');
  f.save(f.inventory);
  assert.notEqual(sourceIdentity(job, f.roots), before);
});

test('coverage identity can include a different owning source root', t => {
  const f = fixture(t);
  const commandRoot = path.join(f.directory, 'command');
  fs.mkdirSync(commandRoot);
  fs.writeFileSync(path.join(commandRoot, 'input.txt'), 'unchanged');
  const roots = { ...f.roots, command: commandRoot };
  const job = { inputs: [{ root: 'command', path: 'input.txt' }], checks: [f.check] };
  const before = sourceIdentity(job, roots);
  f.save({ ...f.inventory, suites: [{ ...f.inventory.suites[0], cases: ['changed'] }] });
  assert.notEqual(sourceIdentity(job, roots), before);
});

test('changed coverage inventories rerun dependent cohorts', async t => {
  const f = pipeline(t);
  f.plan.jobs.push({ ...f.job('dependent'), needs: ['first'] });
  assert.equal((await f.run()).passed, true);
  assert.equal((await f.run()).results[0].reused, true);
  fs.appendFileSync(path.join(f.root, 'inventory.json'), ' ');
  const result = await f.run();
  assert.equal(result.passed, true);
  assert.deepEqual(result.results.map(x => x.reused), [false, false]);
  assert.equal(f.count('first'), 2);
  assert.equal(f.count('dependent'), 2);
});

test('unrelated cohorts retain evidence after another inventory changes', async t => {
  const f = pipeline(t);
  f.plan.jobs.push({ ...f.job('other'), checks: [{ type: 'cases', artifact: 'cases.json' }] });
  await f.run();
  fs.appendFileSync(path.join(f.root, 'inventory.json'), ' ');
  const result = await f.run();
  assert.equal(result.passed, true);
  assert.equal(result.results[1].reused, true);
  assert.equal(f.count('other'), 1);
});

test('a child cannot change its own expected coverage and pass', async t => {
  const f = pipeline(t);
  f.plan.jobs[0].env = { ...f.plan.jobs[0].env, MUTATE: 'yes',
    INVENTORY: path.join(f.root, 'inventory.json') };
  assert.match((await f.run()).results[0].reason, /Source changed/);
});

test('an absent inventory suite fails rather than claiming qualification', async t => {
  const f = pipeline(t);
  f.plan.jobs[0].checks = [{ ...f.check, inventory: { ...f.check.inventory, suite: 'absent' } }];
  assert.equal((await f.run()).passed, false);
  assert.equal((await f.run()).releaseReady, false);
});

test('coverage inventory traversal is rejected', t => {
  const f = fixture(t);
  assert.throws(() => resolveContract({ ...f.check,
    inventory: { ...f.check.inventory, path: '../outside.json' } }, f.roots, ownedPath), /escapes/);
});

test('coverage inventory size is checked before parsing', t => {
  const f = fixture(t);
  fs.truncateSync(path.join(f.root, 'inventory.json'), 2 * 1024 * 1024 + 1);
  assert.throws(() => resolveContract(f.check, f.roots, ownedPath), /bounded regular file/);
});

test('coverage inventory references require an owning root', t => {
  const f = fixture(t);
  assert.throws(() => resolveContract(f.check, {}, ownedPath), /Unknown coverage inventory root/);
});

test('inline expectations remain backward compatible', t => {
  const f = fixture(t);
  assert.doesNotThrow(() => checkEvidence({ type: 'cases', artifact: 'cases.json',
    requiredCases: ['registered case'] }, f.directory, {}));
});

test('BE and FE coverage validators are identical', () => {
  const be = fs.readFileSync(path.join(__dirname, 'qualification-contract.cjs'));
  const fe = fs.readFileSync(path.resolve(__dirname, '../../unfathomably-fe/scripts/qualification-contract.cjs'));
  assert.ok(be.equals(fe));
});

test('TAP coverage contracts enforce the exact registered set', t => {
  const f = fixture(t);
  f.inventory.suites[0] = { id: 'sample', type: 'tap', cases: ['registered case'] };
  f.save(f.inventory);
  const check = { ...f.check, type: 'tap' };
  const tail = 'ok 1 - registered case\n# tests 1\n# pass 1\n# fail 0\n# cancelled 0\n# skipped 0\n# todo 0\n';
  assert.doesNotThrow(() => checkEvidence(check, '', { tail }, f.roots));
  assert.throws(() => checkEvidence(check, '', { tail: tail.replace('registered case', 'other') }, f.roots), /Missing required/);
});

test('Vitest coverage contracts enforce the exact registered set', t => {
  const f = fixture(t);
  f.inventory.suites[0] = { id: 'sample', type: 'vitest', cases: ['registered case'] };
  f.save(f.inventory);
  const report = { numTotalTests: 1, numPassedTests: 1, testResults: [
    { assertionResults: [{ fullName: 'registered case', status: 'passed' }] }] };
  f.writeReport(report);
  assert.doesNotThrow(() => checkEvidence({ ...f.check, type: 'vitest' }, f.directory, {}, f.roots));
  report.testResults[0].assertionResults[0].fullName = 'other';
  f.writeReport(report);
  assert.throws(() => checkEvidence({ ...f.check, type: 'vitest' }, f.directory, {}, f.roots), /Missing required/);
});

test('inline obligations cannot disappear when an inventory is added', t => {
  const f = fixture(t);
  assert.throws(() => resolveContract({ ...f.check, requiredCases: ['missing'] }, f.roots, ownedPath), /Inline case/);
});

test('repeated checks hash each coverage inventory only once', t => {
  const f = fixture(t);
  assert.deepEqual(contractInputs({ checks: [f.check, f.check] }),
    [{ root: 'source', path: 'inventory.json' }]);
});

test('CLI summaries retain failures without embedding log contents', () => {
  const original = { passed: false, releaseReady: false, results: [{ id: 'failed',
    status: 'failed', reason: 'Missing required test case', process: {
      code: 0, signal: null, timedOut: false, bytes: 80000, truncated: true,
      streamSHA256: 'diagnostic-hash', tail: 'large private diagnostic contents' } }] };
  const summary = publicSummary(original);
  assert.equal(summary.results[0].reason, original.results[0].reason);
  assert.equal(summary.results[0].process.truncated, true);
  assert.equal(summary.results[0].process.streamSHA256, 'diagnostic-hash');
  assert.equal(Object.hasOwn(summary.results[0].process, 'tail'), false);
  assert.equal(original.results[0].process.tail, 'large private diagnostic contents');
});

test('CLI summaries preserve completion and artifact evidence', () => {
  const original = { passed: true, releaseReady: false, results: [{ id: 'selected',
    status: 'passed', key: 'source-key', artifacts: [{ path: 'cases.json', sha256: 'digest' }],
    process: { code: 0, bytes: 1, tail: 'x' } }] };
  const summary = publicSummary(original);
  assert.equal(summary.passed, true);
  assert.equal(summary.releaseReady, false);
  assert.deepEqual(summary.results[0].artifacts, original.results[0].artifacts);
  assert.equal(summary.results[0].key, 'source-key');
});

test('BE and FE registered receipt scenarios are identical', () => {
  const be = fs.readFileSync(path.join(__dirname, 'qualification-inventory.json'));
  const fe = fs.readFileSync(path.resolve(__dirname, '../../unfathomably-fe/scripts/qualification-inventory.json'));
  assert.ok(be.equals(fe));
});

test('suite and job IDs require strings before regex validation', t => {
  const f = pipeline(t);
  for (const id of [undefined, null, true]) {
    assert.throws(() => validateInventory({ schema: 1,
      suites: [{ ...f.inventory.suites[0], id }] }), /Invalid/);
    assert.throws(() => validatePlan({ ...f.plan,
      jobs: [{ ...f.plan.jobs[0], id }] }), /Invalid/);
  }
});


test('an absent suite prevents both tool probing and child execution', async t => {
  const f = pipeline(t);
  const probe = path.join(f.directory, 'tool-probe');
  f.plan.jobs[0].env.PROBE = probe;
  f.plan.jobs[0].toolProbe = ['@node', '-e',
    "require('node:fs').writeFileSync(process.env.PROBE, 'ran')"];
  f.plan.jobs[0].checks = [{ ...f.check,
    inventory: { ...f.check.inventory, suite: 'absent' } }];
  const result = await f.run();
  assert.equal(result.passed, false);
  assert.equal(result.releaseReady, false);
  assert.match(result.results[0].reason, /suite is absent/);
  assert.equal(result.results[0].process, undefined);
  assert.equal(fs.existsSync(probe), false);
  assert.equal(fs.existsSync(path.join(f.directory, 'first.count')), false);
});

test('wrong inventory evidence types are rejected before child execution', async t => {
  const f = pipeline(t);
  f.plan.jobs[0].checks = [{ ...f.check, type: 'browser' }];
  const result = await f.run();
  assert.equal(result.passed, false);
  assert.match(result.results[0].reason, /wrong evidence type/);
  assert.equal(fs.existsSync(path.join(f.directory, 'first.count')), false);
});

test('an invalid contract blocks dependents without preventing independent cohorts', async t => {
  const f = pipeline(t);
  f.plan.jobs[0].checks = [{ ...f.check,
    inventory: { ...f.check.inventory, suite: 'absent' } }];
  f.plan.jobs.push({ ...f.job('dependent'), needs: ['first'] });
  f.plan.jobs.push({ ...f.job('other'), checks: [{ type: 'cases', artifact: 'cases.json' }] });
  const result = await f.run();
  assert.deepEqual(result.results.map(item => item.status), ['failed', 'blocked', 'passed']);
  assert.equal(fs.existsSync(path.join(f.directory, 'first.count')), false);
  assert.equal(fs.existsSync(path.join(f.directory, 'dependent.count')), false);
  assert.equal(f.count('other'), 1);
});

/* end of qualification-contract.test.cjs */
