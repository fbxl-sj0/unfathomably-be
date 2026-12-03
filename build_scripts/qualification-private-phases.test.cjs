/*
 * Project: Unfathomably private qualification controls
 * File: qualification-private-phases.test.cjs
 * Purpose: Prevent incomplete or malformed timings from masquerading as proof.
 * Responsibilities: Timing admission, CLI status and launcher command contracts.
 * Does not replace a real isolated launcher run, ExUnit or HA qualification.
 */
'use strict';

const { test } = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawnSync } = require('node:child_process');
const { parsePhaseTimings } = require('./qualification-private-phases.cjs');
const HEADER = 'schema\t1\nphase\tstarted_us\tfinished_us\texit_status\n';
const GOOD = HEADER + 'compile\t1000000\t1500000\t0\nguarded-tests\t1600000\t2600000\t0\n';
const SPLIT = HEADER + 'compile\t1000000\t1500000\t0\nguard-marker\t1600000\t1700000\t0\nexunit\t1800000\t2600000\t0\n';

function cli(t, text) {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'uf-private-phases-'));
  const file = path.join(root, 'phases.tsv');
  fs.writeFileSync(file, text);
  t.after(() => {
    assert.ok(root.startsWith(path.join(os.tmpdir(), 'uf-private-phases-')));
    fs.rmSync(root, { recursive: true });
  });
  return spawnSync(process.execPath, [path.join(__dirname, 'qualification-private-phases.cjs'), file],
    { encoding: 'utf8', timeout: 5000, maxBuffer: 16384, windowsHide: true });
}

test('combined phase evidence records the guarded startup separately from compile', () => {
  const report = parsePhaseTimings(GOOD);
  assert.equal(report.passed, true);
  assert.equal(report.complete, true);
  assert.equal(report.elapsedMs, 1600);
  assert.deepEqual(report.phases.map(phase => phase.elapsedMs), [500, 1000]);
});

test('split launcher evidence requires an explicit historical layout', () => {
  assert.equal(parsePhaseTimings(SPLIT, 'split').passed, true);
});

test('the default layout cannot accept an old three VM execution', () => {
  assert.throws(() => parsePhaseTimings(SPLIT), /phase count/);
});

test('incomplete successful phases cannot claim a passing run', () => {
  const report = parsePhaseTimings(HEADER + 'compile\t1000000\t1500000\t0\n');
  assert.equal(report.passed, false);
  assert.equal(report.complete, false);
});

test('a failed compile cannot be followed by another phase', () => {
  assert.throws(() => parsePhaseTimings(GOOD.replace('1500000\t0', '1500000\t7')), /failed prerequisite/);
});

test('a failed guarded test phase remains a failed run', () => {
  const report = parsePhaseTimings(GOOD.replace('2600000\t0', '2600000\t1'));
  assert.equal(report.complete, true);
  assert.equal(report.passed, false);
});

test('duplicate and out of order phases are rejected', () => {
  assert.throws(() => parsePhaseTimings(GOOD.replace('guarded-tests', 'compile')), /duplicate/);
  assert.throws(() => parsePhaseTimings(GOOD.replace('compile', 'guarded-tests')), /duplicate/);
});

test('overlapping phase windows are rejected', () => {
  assert.throws(() => parsePhaseTimings(GOOD.replace('1600000', '1400000')), /overlaps/);
});

test('backwards phase clocks are rejected', () => {
  assert.throws(() => parsePhaseTimings(GOOD.replace('1500000', '900000')), /time window/);
});

test('phase duration stays inside the private launcher watchdog', () => {
  assert.throws(() => parsePhaseTimings(GOOD.replace('1500000', '901000001')), /time window/);
});

test('timestamps must be bounded safe decimal integers', () => {
  for (const value of ['1.1', '-1', '1e6', '01000000', '9007199254740992']) {
    assert.throws(() => parsePhaseTimings(GOOD.replace('1000000', value)), /decimal/);
  }
});

test('phase schema and column identities must match', () => {
  assert.throws(() => parsePhaseTimings(GOOD.replace('schema\t1', 'schema\t2')), /schema/);
  assert.throws(() => parsePhaseTimings(GOOD.replace('finished_us', 'elapsed_us')), /columns/);
});

test('truncated and redirected line endings are rejected', () => {
  assert.throws(() => parsePhaseTimings(GOOD.slice(0, -1)), /complete LF/);
  assert.throws(() => parsePhaseTimings(GOOD.replaceAll('\n', '\r\n')), /complete LF/);
});

test('exit status must fit the native process status range', () => {
  assert.throws(() => parsePhaseTimings(GOOD.replace('2600000\t0', '2600000\t256')), /process status/);
});

test('oversized timing evidence is rejected before parsing', () => {
  assert.throws(() => parsePhaseTimings('x'.repeat(4097)), /bound/);
});

test('empty evidence and unknown layouts are rejected', () => {
  assert.throws(() => parsePhaseTimings(HEADER), /phase count/);
  assert.throws(() => parsePhaseTimings(GOOD, 'portable'), /layout/);
});

test('the timing CLI preserves successful structured evidence', t => {
  const result = cli(t, GOOD);
  assert.equal(result.error, undefined);
  assert.equal(result.status, 0);
  assert.equal(result.stderr, '');
  assert.deepEqual(JSON.parse(result.stdout), parsePhaseTimings(GOOD));
});

test('the timing CLI cannot turn an incomplete run into success', t => {
  const result = cli(t, HEADER + 'compile\t1000000\t1500000\t0\n');
  assert.equal(result.error, undefined);
  assert.equal(result.status, 1);
  assert.equal(JSON.parse(result.stdout).passed, false);
});

test('the launcher keeps strict compile and a single guarded test VM', () => {
  const source = fs.readFileSync(path.join(__dirname, 'qualification-private.sh'), 'utf8');
  assert.ok(source.includes('phase_cmd compile compile --warnings-as-errors --no-all-warnings "${DEPENDENCY_OPTIONS[@]}"'));
  assert.match(source, /DEPENDENCY_OPTIONS=\(--no-deps-check\)/);
  assert.match(source, /dependency_cmd invalidate/);
  assert.match(source, /dependency_cmd seal "\$DEPENDENCY_KEY"/);
  assert.match(source, /phase_cmd guarded-tests run --no-start --no-compile --no-deps-check --require "\$SOURCE\/build_scripts\/qualification-marker\.exs" "\$SOURCE\/build_scripts\/qualification-exunit\.exs"/);
  assert.equal((source.match(/^phase_cmd /gm) || []).length, 2);
  assert.match(source, /if mix_cmd "\$@" 2>&1 \| tail -c 2097152 >&2; then/);
});

test('the launcher retains namespace source and independent teardown guards', () => {
  const source = fs.readFileSync(path.join(__dirname, 'qualification-private.sh'), 'utf8');
  assert.match(source, /unshare --net/);
  assert.match(source, /flock -n 9/);
  assert.match(source, /source-guards-after\.log/);
  assert.match(source, /postgres-independent\.log/);
  assert.match(source, /postgres-stopped\.txt/);
  assert.match(source, /trap finish EXIT/);
  assert.match(source, /epmd -kill/);
  assert.match(source, /set -Eeuo pipefail/);
});

/* end of qualification-private-phases.test.cjs */
