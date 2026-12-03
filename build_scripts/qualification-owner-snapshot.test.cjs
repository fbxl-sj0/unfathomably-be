/*
 * Project: Unfathomably qualification infrastructure
 * File: qualification-owner-snapshot.test.cjs
 * Purpose: Prove bounded identity and interruption recovery contracts.
 * Responsibilities: Owned temporary fixtures and explicit failure assertions.
 * Does not read project owners, contact peers or prove release readiness.
 * SPDX-License-Identifier: AGPL-3.0-only
 */
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { spawnSync } = require('node:child_process');
const { captureOwners, normalizeOwner } = require('./qualification-owner-snapshot.cjs');
const digest = body => crypto.createHash('sha256').update(body).digest('hex');

function fixture(t) {
  const temporaryRoot = path.resolve(os.tmpdir());
  const base = fs.mkdtempSync(path.join(temporaryRoot, 'uf-owner-contract-'));
  t.after(() => {
    if (!path.resolve(base).startsWith(temporaryRoot + path.sep)) throw new Error('Unsafe fixture cleanup');
    fs.rmSync(base, { recursive: true, force: true });
  });
  const root = path.join(base, 'source');
  const state = path.join(base, 'state');
  fs.mkdirSync(root);
  fs.mkdirSync(state);
  const file = path.join(root, 'owner.ex');
  const text = '# owned fixture\n';
  fs.writeFileSync(file, text);
  const owner = { Path: file, CurrentSHA256: digest(text) };
  const capture = (requests = [owner], extra = {}) => captureOwners({ requests, roots: [root], state, ...extra });
  return { base, root, state, file, text, owner, capture };
}

test('current receipt identity is parsed explicitly', t => {
  const f = fixture(t);
  assert.equal(f.capture().selected[0].SHA256, f.owner.CurrentSHA256);
});

test('an explicit pinned SHA256 remains supported', t => {
  const f = fixture(t);
  assert.equal(f.capture([{ Path: f.file, SHA256: f.owner.CurrentSHA256 }]).canonicalReads, 1);
});

test('a before-only receipt cannot become a current identity', t => {
  const f = fixture(t);
  assert.throws(() => normalizeOwner({ Path: f.file, BeforeSHA256: f.owner.CurrentSHA256 }), /unambiguous/);
});

test('conflicting identity fields are rejected', t => {
  const f = fixture(t);
  assert.throws(() => f.capture([{ ...f.owner, SHA256: '0'.repeat(64) }]), /unambiguous/);
});

test('missing identities are rejected before source access', t => {
  const f = fixture(t);
  assert.throws(() => f.capture([{ Path: f.file }]), /unambiguous/);
});

test('cached bodies do not repeat canonical reads', t => {
  const f = fixture(t);
  f.capture();
  fs.writeFileSync(f.file, '# changed after the frozen pass\n');
  const result = f.capture();
  assert.equal(result.canonicalReads, 0);
  assert.equal(result.cachedOwners, 1);
  assert.equal(result.selected[0].Text, f.text);
});

test('an interrupted later owner preserves the successful first owner', t => {
  const f = fixture(t);
  const second = { Path: path.join(f.root, 'missing.ex'), SHA256: digest('second\n') };
  assert.throws(() => f.capture([f.owner, second]), /ENOENT/);
  fs.writeFileSync(second.Path, 'second\n');
  const result = f.capture([f.owner, second]);
  assert.equal(result.canonicalReads, 1);
  assert.equal(result.cachedOwners, 1);
});

test('changed source identities never acquire a snapshot', t => {
  const f = fixture(t);
  assert.throws(() => f.capture([{ Path: f.file, SHA256: '0'.repeat(64) }]), /identity changed/);
});

test('owner byte limits are enforced', t => {
  const f = fixture(t);
  const body = Buffer.alloc(1024 * 1024 + 1, 65);
  fs.writeFileSync(f.file, body);
  assert.throws(() => f.capture([{ Path: f.file, SHA256: digest(body) }]), /bounded regular/);
});

test('invalid UTF-8 cannot silently change an owner body', t => {
  const f = fixture(t);
  const body = Buffer.from([0xff, 0xfe]);
  fs.writeFileSync(f.file, body);
  assert.throws(() => f.capture([{ Path: f.file, SHA256: digest(body) }]), /UTF-8/);
});

test('directories are not source owners', t => {
  const f = fixture(t);
  assert.throws(() => f.capture([{ Path: f.root, SHA256: digest('') }]), /bounded regular/);
});

test('owners outside the explicit root are rejected', t => {
  const f = fixture(t);
  const outside = path.join(f.base, 'outside.ex');
  fs.writeFileSync(outside, 'outside\n');
  assert.throws(() => f.capture([{ Path: outside, SHA256: digest('outside\n') }]), /escapes/);
});

test('snapshot state cannot be placed inside source', t => {
  const f = fixture(t);
  assert.throws(() => f.capture([f.owner], { state: path.join(f.root, 'state') }), /outside source/);
});

test('equal bodies under different paths have distinct owner snapshots', t => {
  const f = fixture(t);
  const second = path.join(f.root, 'other.ex');
  fs.writeFileSync(second, f.text);
  const result = f.capture([f.owner, { Path: second, SHA256: f.owner.CurrentSHA256 }]);
  assert.equal(result.canonicalReads, 2);
  assert.equal(new Set(result.selected.map(row => row.Path)).size, 2);
});

test('duplicate owners are rejected', t => {
  const f = fixture(t);
  assert.throws(() => f.capture([f.owner, f.owner]), /Duplicate/);
});

test('batch count limits are enforced', t => {
  const f = fixture(t);
  assert.throws(() => f.capture(Array(65).fill(f.owner)), /bounded explicit/);
});

test('an existing aggregate is not overwritten', t => {
  const f = fixture(t);
  const output = path.join(f.state, 'result.json');
  fs.writeFileSync(output, '{}\n');
  assert.throws(() => f.capture([f.owner], { output }), /Aggregate must be new/);
});

test('aggregates cannot escape snapshot state', t => {
  const f = fixture(t);
  assert.throws(() => f.capture([f.owner], { output: path.join(f.base, 'result.json') }), /Aggregate must be new/);
});

test('the CLI emits metadata rather than entire source bodies', t => {
  const f = fixture(t);
  const requests = path.join(f.state, 'requests.json');
  const output = path.join(f.state, 'result.json');
  fs.writeFileSync(requests, JSON.stringify([f.owner]));
  const result = spawnSync(process.execPath, [path.join(__dirname, 'qualification-owner-snapshot.cjs'), '--root', f.root, '--state', f.state, '--requests', requests, '--output', output], { encoding: 'utf8' });
  assert.equal(result.status, 0, result.stderr);
  assert.equal(JSON.parse(result.stdout).owners, 1);
  assert.equal(result.stdout.includes('owned fixture'), false);
});

test('unknown CLI arguments fail without capturing owners', () => {
  const result = spawnSync(process.execPath, [path.join(__dirname, 'qualification-owner-snapshot.cjs'), '--unknown', 'value'], { encoding: 'utf8' });
  assert.equal(result.status, 1);
  assert.match(result.stderr, /Invalid snapshot arguments/);
});

/* end of qualification-owner-snapshot.test.cjs */
