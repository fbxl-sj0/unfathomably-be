/*
 * Project: Unfathomably qualification infrastructure
 * File: qualification-frozen-source.test.cjs
 * Purpose: Prove exact-body recovery and bounded snapshot reads.
 * Responsibilities: identity, ownership, corruption and resource limits.
 * Does not inspect real source or create persistent backup directories.
 */
'use strict';

const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const crypto = require('node:crypto');
const { locate } = require('./qualification-frozen-source.cjs');

function fixture(t) {
  const temporaryRoot = fs.realpathSync(os.tmpdir());
  const root = fs.mkdtempSync(path.join(temporaryRoot, 'uf-frozen-source-'));
  const ownedRoot = fs.realpathSync(root);
  assert.equal(path.dirname(ownedRoot), temporaryRoot);
  // This test owns one newly created directory. Never derive cleanup from an
  // audit record or a caller-supplied canonical source path.
  t.after(() => {
    assert.equal(fs.realpathSync(root), ownedRoot);
    assert.equal(path.dirname(ownedRoot), temporaryRoot);
    assert.ok(fs.readdirSync(root, { withFileTypes: true })
      .every(entry => entry.isFile() && !entry.isSymbolicLink()));
    fs.rmSync(root, { recursive: true });
  });
  const source = path.join(root, 'never-created-canonical.ex');
  const hash = value => crypto.createHash('sha256').update(value).digest('hex');
  const owner = Text => ({ Path: source, Text, SHA256: hash(Text) });
  const write = (name, value) => fs.writeFileSync(path.join(root, name), JSON.stringify(value));
  const request = Text => [{ Path: source, SHA256: hash(Text) }];
  return { root, source, owner, write, request };
}

test('recovers a pinned source without opening its canonical path', t => {
  const f = fixture(t);
  f.write('native-001-before-index.json', [f.owner('old')]);
  f.write('native-002-source-phase.json', { Owners: [f.owner('current')] });
  const result = locate({ stateRoot: f.root, requests: f.request('current') });
  assert.equal(result.selected[0].Text, 'current');
  assert.equal(result.selected[0].SHA256, f.request('current')[0].SHA256);
  assert.deepEqual(result.missing, []);
  assert.equal(fs.existsSync(f.source), false);
});

test('missing current ownership cannot fall back to an older source body', t => {
  const f = fixture(t);
  f.write('native-001-before-index.json', [f.owner('old')]);
  const result = locate({ stateRoot: f.root, requests: f.request('current') });
  assert.deepEqual(result.selected, []);
  assert.equal(result.missing.length, 1);
});

test('a corrupted frozen body cannot borrow a recorded hash', t => {
  const f = fixture(t);
  f.write('native-001-before-index.json', [{ ...f.owner('current'), Text: 'changed' }]);
  assert.throws(() => locate({ stateRoot: f.root, requests: f.request('current') }), /disagrees/);
});

test('an identical body in multiple snapshots has deterministic evidence', t => {
  const f = fixture(t);
  f.write('native-002-source-phase.json', { Owners: [f.owner('current')] });
  f.write('native-001-before-index.json', [f.owner('current')]);
  const result = locate({ stateRoot: f.root, requests: f.request('current') });
  assert.equal(result.selected.length, 1);
  assert.match(result.selected[0].EvidenceArtifact, /native-001-before-index\.json$/);
});

test('duplicate source requests are rejected before snapshot traversal', t => {
  const f = fixture(t);
  const requests = [...f.request('current'), ...f.request('current')];
  assert.throws(() => locate({ stateRoot: f.root, requests }), /Duplicate/);
});

test('relative source ownership is not accepted', t => {
  const f = fixture(t);
  const requests = [{ Path: 'relative/source.ex', SHA256: f.request('current')[0].SHA256 }];
  assert.throws(() => locate({ stateRoot: f.root, requests }), /absolute/);
});

test('source ownership requires a complete content hash', t => {
  const f = fixture(t);
  assert.throws(() => locate({ stateRoot: f.root, requests: [{ Path: f.source, SHA256: 'abc' }] }), /SHA-256/);
});

test('snapshot count cannot exceed its declared read budget', t => {
  const f = fixture(t);
  f.write('native-001-before-index.json', [f.owner('current')]);
  f.write('native-002-source-phase.json', { Owners: [] });
  assert.throws(() => locate({ stateRoot: f.root, requests: f.request('current'),
    limits: { files: 1, bytes: 1024, fileBytes: 1024 } }), /file budget/);
});

test('an oversized snapshot is rejected before reading its body', t => {
  const f = fixture(t);
  f.write('native-001-before-index.json', [f.owner('current')]);
  assert.throws(() => locate({ stateRoot: f.root, requests: f.request('current'),
    limits: { files: 4, bytes: 1024, fileBytes: 1 } }), /byte budget/);
});

test('unrelated evidence is not traversed as a source snapshot', t => {
  const f = fixture(t);
  f.write('unrelated-audit.json', [f.owner('current')]);
  const result = locate({ stateRoot: f.root, requests: f.request('current') });
  assert.equal(result.filesRead, 0);
  assert.equal(result.missing.length, 1);
});

/* end of qualification-frozen-source.test.cjs */
