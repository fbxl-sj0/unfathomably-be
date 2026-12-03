/*
 * Project: Unfathomably qualification tooling
 * File: qualification-flat-tap.test.cjs
 * Purpose: keep portable test evidence complete without invented counters.
 * Responsibilities: actual plans, numbered records and shared-runner integration.
 * This file does not communicate with peers, browsers or production services.
 */
'use strict';
const assert = require('node:assert/strict');
const test = require('node:test');
const { validateFlatTap } = require('./qualification-flat-tap.cjs');
const { checkEvidence } = require('./qualification-runner.cjs');
const check = { type: 'tap', tapFormat: 'flat', requiredCases: ['one', 'two'], exactCases: true };
const complete = 'TAP version 13\n1..2\nok 1 - one\nok 2 - two\n';
const rejects = output => assert.throws(() => validateFlatTap(check, output));
test('flat_tap_accepts_complete_leading_plan', () => {
  assert.equal(validateFlatTap(check, complete).tests, 2);
});
test('flat_tap_accepts_complete_trailing_plan', () => {
  assert.equal(validateFlatTap(check, 'TAP version 13\nok 1 - one\nok 2 - two\n1..2\n').tests, 2);
});
test('flat_tap_rejects_missing_plan', () => rejects(complete.replace('1..2\n', '')));
test('flat_tap_rejects_duplicate_plan', () => rejects(complete + '1..2\n'));
test('flat_tap_rejects_empty_plan', () => rejects('TAP version 13\n1..0\n'));
test('flat_tap_rejects_missing_case', () => rejects(complete.replace('ok 2 - two\n', '')));
test('flat_tap_rejects_duplicate_case', () => rejects(complete.replace('ok 2 - two', 'ok 2 - one')));
test('flat_tap_rejects_wrong_ordinal', () => rejects(complete.replace('ok 2 - two', 'ok 3 - two')));
test('flat_tap_rejects_failed_case', () => rejects(complete.replace('ok 2 - two', 'not ok 2 - two')));
test('flat_tap_rejects_skipped_case', () => rejects(complete.replace('ok 2 - two', 'ok 2 - two # SKIP')));
test('flat_tap_rejects_todo_case', () => rejects(complete.replace('ok 2 - two', 'ok 2 - two # TODO')));
test('flat_tap_rejects_bailout', () => rejects(complete + 'Bail out! database vanished\n'));
test('flat_tap_rejects_unregistered_case', () => rejects(complete.replace('two', 'three')));
test('flat_tap_rejects_empty_expectations', () => {
  assert.throws(() => validateFlatTap({ ...check, requiredCases: [] }, complete));
});
test('flat_tap_rejects_node_summary_without_records', () => {
  rejects('# tests 2\n# pass 2\n# fail 0\n# cancelled 0\n# skipped 0\n# todo 0\n');
});
test('flat_tap_runner_uses_actual_transcript', () => {
  assert.doesNotThrow(() => checkEvidence(check, '.', { code: 0, tail: complete }, {}));
  assert.throws(() => checkEvidence(check, '.', { code: 0, tail: complete.replace('1..2', '1..3') }, {}));
});
/* end of qualification-flat-tap.test.cjs */
