/*
 * Project: Unfathomably qualification tests
 * File: qualification-runner.test.cjs
 * Purpose: Prove receipts cannot disguise incomplete or stale qualification.
 * Responsibilities: Resume, dependency, resource and negative-evidence controls.
 * Does not emulate production federation or count fixture results as HA proof.
 */
'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { runPlan, validatePlan, checkEvidence, ownedPath } = require('./qualification-runner.cjs');

const CHILD = `
'use strict';
const fs = require('node:fs');
const mode = process.argv[2];
const report = process.argv[3];
const count = Number(fs.existsSync(process.env.COUNTER) ? fs.readFileSync(process.env.COUNTER, 'utf8') : 0);
fs.writeFileSync(process.env.COUNTER, String(count + 1));
if (mode === 'fail') process.exit(7);
if (mode === 'hang') setInterval(() => {}, 1000);
else {
 if (mode === 'change') fs.appendFileSync(process.env.INPUT, 'changed');
 if (mode === 'large') process.stdout.write(Buffer.alloc(3 * 1024 * 1024, 120));
 let cases = [{ id: 'fixture case', status: 'passed' }];
 if (mode === 'empty') cases = [];
 if (mode === 'skip') cases[0].status = 'skipped';
 if (mode === 'duplicate') cases.push({ ...cases[0] });
 const result = { schema: 1, cases };
 if (mode === 'inventory') result.inventory = [{ id: 'omitted', selected: true }];
 if (mode === 'stdout') process.stdout.write(JSON.stringify(result));
 else fs.writeFileSync(report, JSON.stringify(result));
}
`;

function fixture(t) {
  const directory = fs.mkdtempSync(path.join(os.tmpdir(), 'uf-qualification-'));
  const root = path.join(directory, 'inputs');
  fs.mkdirSync(root);
  fs.writeFileSync(path.join(root, 'task.cjs'), CHILD);
  fs.writeFileSync(path.join(root, 'config.txt'), 'initial');
  t.after(() => {
    assert.ok(directory.startsWith(path.join(os.tmpdir(), 'uf-qualification-')));
    fs.rmSync(directory, { recursive: true });
  });
  const job = (id, mode = 'cases') => ({
    id, kind: 'test', root: 'source', profiles: ['infrastructure'], needs: [],
    inputs: [{ root: 'source', path: 'task.cjs' }, { root: 'source', path: 'config.txt' }],
    command: ['@node', 'task.cjs', mode, '@report/cases.json'],
    reports: ['cases.json'], checks: [{ type: 'cases', artifact: 'cases.json', requiredCases: ['fixture case'] }],
    env: { COUNTER: path.join(directory, `${id}.count`), INPUT: path.join(root, 'config.txt') },
    envKeys: ['QUALIFICATION_TEST_CONTEXT'], timeoutMs: 5000,
  });
  const plan = { schema: 1, roots: { source: root }, jobs: [job('first')], releaseJobs: [] };
  const options = { state: path.join(directory, 'receipts'), profile: 'infrastructure' };
  const run = () => runPlan(plan, options);
  const count = id => Number(fs.readFileSync(path.join(directory, `${id}.count`), 'utf8'));
  return { directory, root, job, plan, options, run, count };
}

test('reuses only unchanged successful evidence', async t => {
  const f = fixture(t);
  assert.equal((await f.run()).passed, true);
  assert.equal((await f.run()).results[0].reused, true);
  assert.equal(f.count('first'), 1);
});

test('source changes rerun their dependent stages', async t => {
  const f = fixture(t);
  f.plan.jobs.push({ ...f.job('dependent'), needs: ['first'] });
  await f.run();
  fs.appendFileSync(path.join(f.root, 'config.txt'), 'new');
  assert.equal((await f.run()).passed, true);
  assert.equal(f.count('first'), 2);
  assert.equal(f.count('dependent'), 2);
});

test('unrelated stages retain valid evidence', async t => {
  const f = fixture(t);
  f.plan.jobs.push({ ...f.job('other'), inputs: [{ root: 'source', path: 'task.cjs' }] });
  await f.run();
  fs.appendFileSync(path.join(f.root, 'config.txt'), 'new');
  assert.equal((await f.run()).results[1].reused, true);
  assert.equal(f.count('other'), 1);
});

test('configuration changes invalidate evidence', async t => {
  const f = fixture(t);
  f.plan.jobs[0].env.QUALIFICATION_TEST_CONTEXT = 'one';
  await f.run();
  f.plan.jobs[0].env.QUALIFICATION_TEST_CONTEXT = 'two';
  assert.equal((await f.run()).results[0].reused, false);
  assert.equal(f.count('first'), 2);
});

test('changed artifacts are never reused', async t => {
  const f = fixture(t);
  await f.run();
  const jobDir = path.join(f.options.state, 'first');
  const generation = fs.readdirSync(jobDir)[0];
  fs.writeFileSync(path.join(jobDir, generation, 'cases.json'), '{}');
  assert.equal((await f.run()).passed, true);
  assert.equal(f.count('first'), 2);
});

test('failed runs are retried', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'fail');
  assert.equal((await f.run()).passed, false);
  assert.equal((await f.run()).passed, false);
  assert.equal(f.count('first'), 2);
});

test('zero test passes are rejected', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'empty');
  assert.match((await f.run()).results[0].reason, /Empty/);
});

test('skipped tests are rejected', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'skip');
  assert.equal((await f.run()).passed, false);
});

test('missing expected cases are rejected', async t => {
  const f = fixture(t);
  f.plan.jobs[0].checks[0].requiredCases.push('missing case');
  assert.match((await f.run()).results[0].reason, /Missing required/);
});

test('duplicate cases are rejected', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'duplicate');
  assert.match((await f.run()).results[0].reason, /Duplicate/);
});

test('inventory omissions are rejected', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'inventory');
  assert.match((await f.run()).results[0].reason, /Inventory/);
});

test('source mutations during a job invalidate its proof', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'change');
  assert.match((await f.run()).results[0].reason, /Source changed/);
});

test('failed prerequisites block dependents but not independent stages', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'fail');
  f.plan.jobs.push({ ...f.job('dependent'), needs: ['first'] }, f.job('other'));
  const result = await f.run();
  assert.deepEqual(result.results.map(x => x.status), ['failed', 'blocked', 'passed']);
});

test('unconfigured external gates prevent release readiness', async t => {
  const f = fixture(t);
  f.plan.jobs.push({ ...f.job('ha'), kind: 'external', command: null });
  f.plan.releaseJobs = ['first', 'ha'];
  const result = await f.run();
  assert.equal(result.passed, false);
  assert.equal(result.releaseReady, false);
});

test('selected profiles cannot claim a complete release', async t => {
  const f = fixture(t);
  f.plan.jobs.push({ ...f.job('ha'), profiles: ['release'], command: null, kind: 'external' });
  f.plan.releaseJobs = ['first', 'ha'];
  const result = await f.run();
  assert.equal(result.passed, true);
  assert.equal(result.releaseReady, false);
});

test('dependency cycles are rejected before execution', t => {
  const f = fixture(t);
  f.plan.jobs[0].needs = ['first'];
  assert.throws(() => validatePlan(f.plan), /cycle/);
});

test('source and artifact traversal is rejected', t => {
  const f = fixture(t);
  assert.throws(() => ownedPath(f.root, '../unowned'), /escapes/);
  assert.throws(() => ownedPath(f.root, path.resolve(f.root, 'absolute')), /relative/);
});

test('existing locks are not removed or replaced', async t => {
  const f = fixture(t);
  await f.run();
  const lock = path.join(f.options.state, 'lock.json');
  fs.writeFileSync(lock, '{"nonce":"other"}');
  await assert.rejects(f.run(), /EEXIST/);
  assert.equal(fs.readFileSync(lock, 'utf8'), '{"nonce":"other"}');
});

test('unowned state directories are refused', async t => {
  const f = fixture(t);
  fs.mkdirSync(f.options.state);
  await assert.rejects(f.run());
  assert.deepEqual(fs.readdirSync(f.options.state), []);
});

test('completion times out and terminates the owned process', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = { ...f.job('first', 'hang'), timeoutMs: 200 };
  const started = Date.now();
  assert.match((await f.run()).results[0].reason, /timed out/);
  assert.ok(Date.now() - started < 7000);
});

test('verbose commands produce bounded logs', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'large');
  const result = await f.run();
  assert.equal(result.passed, true);
  assert.equal(result.results[0].process.truncated, true);
  const jobDir = path.join(f.options.state, 'first');
  assert.ok(fs.statSync(path.join(jobDir, fs.readdirSync(jobDir)[0], 'output.log')).size < 1200000);
});

test('only two completed generations are retained', async t => {
  const f = fixture(t);
  for (let i = 0; i < 4; i++) {
    fs.writeFileSync(path.join(f.root, 'config.txt'), String(i));
    assert.equal((await f.run()).passed, true);
  }
  assert.equal(fs.readdirSync(path.join(f.options.state, 'first')).length, 2);
});

test('TAP summaries cannot hide skipped or missing tests', () => {
  const tail = 'ok 1 - case\n# tests 1\n# pass 1\n# fail 0\n# cancelled 0\n# skipped 0\n# todo 0\n';
  assert.doesNotThrow(() => checkEvidence({ type: 'tap', requiredCases: ['case'] }, '', { tail }));
  assert.throws(() => checkEvidence({ type: 'tap' }, '', { tail: tail.replace('# skipped 0', '# skipped 1') }));
  assert.throws(() => checkEvidence({ type: 'tap', requiredCases: ['missing'] }, '', { tail }));
});

test('browser evidence requires every route and backend observation', t => {
  const f = fixture(t);
  const report = { authenticated: true, observationMs: 600000, failures: [], signals: [],
    pages: [{ requestedPath: '/home', failed: false, observedMs: 600000, events: [], startedAt: '2026-10-07T00:00:00Z', finishedAt: '2026-10-07T00:10:00Z' }],
    backend: { checked: true, nodes: ['private-node'], errors: [], warnings: [], startedAt: '2026-10-07T00:00:00Z', finishedAt: '2026-10-07T00:10:00Z' } };
  const file = path.join(f.directory, 'browser.json');
  const check = { type: 'browser', artifact: 'browser.json', authenticated: true, routes: ['/home'], nodes: ['private-node'], observationMs: 600000 };
  fs.writeFileSync(file, JSON.stringify(report));
  assert.doesNotThrow(() => checkEvidence(check, f.directory, {}));
  assert.throws(() => checkEvidence({ ...check, routes: ['/missing'] }, f.directory, {}));
  delete report.backend;
  fs.writeFileSync(file, JSON.stringify(report));
  assert.throws(() => checkEvidence(check, f.directory, {}));
});

test('BE and FE runner implementations are identical', () => {
  const be = fs.readFileSync(path.join(__dirname, 'qualification-runner.cjs'));
  const fe = fs.readFileSync(path.resolve(__dirname, '../../unfathomably-fe/scripts/qualification-runner.cjs'));
  assert.ok(be.equals(fe));
});

test('stdout JSON remains separate from command logs', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = { ...f.job('first', 'stdout'), stdoutArtifact: 'cases.json' };
  assert.equal((await f.run()).passed, true);
  assert.equal((await f.run()).results[0].reused, true);
});

test('failed evidence retains command diagnostics', async t => {
  const f = fixture(t);
  f.plan.jobs[0] = f.job('first', 'empty');
  const result = await f.run();
  assert.equal(result.passed, false);
  assert.equal(result.results[0].process.code, 0);
  assert.ok(result.results[0].process.streamSHA256);
});

test('malformed case identifiers are rejected', t => {
  const f = fixture(t);
  fs.writeFileSync(path.join(f.directory, 'cases.json'), JSON.stringify({ schema: 1, cases: [{ status: 'passed' }] }));
  assert.throws(() => checkEvidence({ type: 'cases', artifact: 'cases.json' }, f.directory, {}), /identifier/);
});

test('browser timestamps and backend windows are validated', t => {
  const f = fixture(t);
  const report = { authenticated: false, observationMs: 600000, failures: [], signals: [],
    pages: [{ requestedPath: '/', failed: false, observedMs: 600000, events: [], startedAt: 'invalid', finishedAt: 'invalid' }],
    backend: { checked: true, nodes: ['a'], errors: [], warnings: [], startedAt: '2026-10-07T00:00:00Z', finishedAt: '2026-10-07T00:10:00Z' } };
  const file = path.join(f.directory, 'browser.json');
  const check = { type: 'browser', artifact: 'browser.json', authenticated: false, routes: ['/'], nodes: ['a'], observationMs: 600000 };
  fs.writeFileSync(file, JSON.stringify(report));
  assert.throws(() => checkEvidence(check, f.directory, {}), /route observation/);
  report.pages[0].startedAt = '2026-10-07T00:00:00Z';
  report.pages[0].finishedAt = '2026-10-07T00:10:00Z';
  report.backend.finishedAt = '2026-10-07T00:09:59Z';
  fs.writeFileSync(file, JSON.stringify(report));
  assert.throws(() => checkEvidence(check, f.directory, {}), /Backend observation/);
});


test('lock cleanup failures preserve the original plan error', async t => {
  const f = fixture(t);
  const lock = path.join(f.options.state, 'lock.json');
  const read = fs.readFileSync;
  t.mock.method(fs, 'readFileSync', function(filename, ...args) {
    if (filename === lock) return '{"nonce":"other"}';
    return read.call(this, filename, ...args);
  });
  f.options.profile = 'absent';
  await assert.rejects(f.run(), failure => {
    assert.ok(failure instanceof AggregateError);
    assert.equal(failure.cause.message, 'Profile contains no qualification jobs');
    assert.equal(failure.errors[0].message, 'Profile contains no qualification jobs');
    assert.equal(failure.errors[1].message, 'Qualification lock ownership changed');
    return true;
  });
  assert.ok(fs.existsSync(lock));
});

test('lock cleanup failure prevents release readiness', async t => {
  const f = fixture(t);
  const lock = path.join(f.options.state, 'lock.json');
  const read = fs.readFileSync;
  t.mock.method(fs, 'readFileSync', function(filename, ...args) {
    if (filename === lock) return '{"nonce":"other"}';
    return read.call(this, filename, ...args);
  });
  f.plan.releaseJobs = ['first'];
  await assert.rejects(f.run(), /Qualification lock ownership changed/);
  const latest = JSON.parse(read(path.join(f.options.state, 'latest.json'), 'utf8'));
  assert.equal(latest.passed, false);
  assert.equal(latest.releaseReady, false);
  assert.equal(latest.cleanupFailure, 'Qualification lock ownership changed');
  assert.ok(fs.existsSync(lock));
});

/* end of qualification-runner.test.cjs */
