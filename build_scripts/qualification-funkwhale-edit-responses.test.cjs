/*
 * Unfathomably federation workflow qualification
 * File: qualification-funkwhale-edit-responses.test.cjs
 * Purpose: Keep optimistic concurrency assertions aligned with revision safety.
 * Responsibilities: Test the actual browser driver's response classifier.
 * This file does not qualify browser controls, backend writes or federation.
 */

'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, 'unfathomably-funkwhale-workflow-browser.cjs'), 'utf8');
const start = source.indexOf('function classifyAudioEditResponses(');
const end = source.indexOf('\nasync function editLocalAudio(', start);
assert.ok(start >= 0 && end > start, 'The actual response classifier must be present');
const context = { module: { exports: undefined } };
vm.runInNewContext(`${source.slice(start, end)}\nmodule.exports = classifyAudioEditResponses;`, context);
const classify = (statuses, concurrent) => JSON.parse(JSON.stringify(context.module.exports(statuses, concurrent)));

test('accepts an ordinary successful edit', () => {
  assert.deepEqual(classify([200], false), { accepted: [0], conflicts: [] });
});
test('accepts a first-tab winner and explicit second-tab conflict', () => {
  assert.deepEqual(classify([200, 409], true), { accepted: [0], conflicts: [1] });
});
test('accepts either tab winning the race', () => {
  assert.deepEqual(classify([409, 200], true), { accepted: [1], conflicts: [0] });
});
for (const [label, statuses, concurrent] of [
  ['an ordinary conflict', [409], false],
  ['two stale writes succeeding', [200, 200], true],
  ['two conflicts with no winner', [409, 409], true],
  ['a server error', [200, 500], true],
  ['an authentication failure', [200, 401], true],
  ['a missing submission', [200], true],
  ['an extra submission', [200, 409, 200], true],
]) {
  test(`rejects ${label}`, () => {
    assert.throws(() => classify(statuses, concurrent), /Unexpected audio edit responses/);
  });
}

/* end of qualification-funkwhale-edit-responses.test.cjs */
