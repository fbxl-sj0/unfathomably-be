/*
 * Project: Unfathomably private qualification
 * File: qualification-case-contract.test.cjs
 * Purpose: Prove exact registration contracts and fail-closed negative controls.
 * Responsibilities: Source pins, parameterized case coverage and bounded inventories.
 * Does not execute backend fixtures or substitute results for registered scope.
 */
'use strict';
const test = require('node:test');
const assert = require('node:assert/strict');
const {deriveCaseContract} = require('../qualification-case-contract.cjs');

const file = 'test/pleroma/parameterized_test.exs';
const digest = 'a'.repeat(64);
function fixture() {
  return {
    report: {schema: 1, scope: 'unit', sourceDigest: digest, inventory: [
      {id: 'Elixir.Pleroma.ParameterizedTest:test value 2', file, selected: true, exclusion: null},
      {id: 'Elixir.Pleroma.ParameterizedTest:test value 1', file, selected: true, exclusion: null}
    ], cases: [{id: 'outcomes are not scope', status: 'failed'}]},
    options: {sourceDigest: digest, files: [file], expectedCounts: {[file]: 2}}
  };
}
function derive(value) { return deriveCaseContract(value.report, value.options); }

test('parameterized registration defines scope independently of outcomes', () => {
  const contract = derive(fixture());
  assert.equal(contract.cases.length, 2);
  assert.equal(contract.basis, 'compiled_before_run_registration_inventory');
  assert.equal(contract.sourceDigest, digest);
  assert.deepEqual(contract.cases.map(entry => entry.id), [
    'Elixir.Pleroma.ParameterizedTest:test value 1',
    'Elixir.Pleroma.ParameterizedTest:test value 2'
  ]);
});

test('contract derivation does not mutate registration or caller options', () => {
  const value = fixture(), original = JSON.stringify(value);
  derive(value);
  assert.equal(JSON.stringify(value), original);
});

test('a changed source digest is refused', () => {
  const value = fixture(); value.report.sourceDigest = 'b'.repeat(64);
  assert.throws(() => derive(value), /source identity/);
});

test('duplicate registered cases are refused', () => {
  const value = fixture(); value.report.inventory[1] = {...value.report.inventory[0]};
  assert.throws(() => derive(value), /duplicate owner/);
});

test('unowned or missing source files are refused', () => {
  const value = fixture(); value.report.inventory[1].file = 'test/other_test.exs';
  assert.throws(() => derive(value), /invalid, excluded or duplicate owner/);
  const missing = fixture(); missing.options.files.push('test/missing_test.exs');
  missing.options.expectedCounts['test/missing_test.exs'] = 1;
  assert.throws(() => derive(missing), /per-file case counts/);
});

test('per-file count mismatches are refused', () => {
  const value = fixture(); value.options.expectedCounts[file] = 3;
  assert.throws(() => derive(value), /per-file case counts/);
});

test('excluded or filtered registration cannot confer full cohort coverage', () => {
  for (const change of [{selected: false}, {exclusion: 'erratic'}]) {
    const value = fixture(); Object.assign(value.report.inventory[0], change);
    assert.throws(() => derive(value), /excluded/);
  }
});

test('indirect and escaped file paths are refused', () => {
  for (const escaped of ['../test/fixture.exs', 'test/../fixture.exs', '/test/fixture.exs']) {
    const value = fixture(); value.options.files = [escaped];
    value.options.expectedCounts = {[escaped]: 2};
    assert.throws(() => derive(value), /owned test files/);
  }
});

test('outcome records cannot replace a missing registration inventory', () => {
  const value = fixture(); delete value.report.inventory;
  assert.throws(() => derive(value), /inventory is missing/);
});

test('malformed or oversized case identities are refused', () => {
  for (const id of ['Elixir.Pleroma.Test:test bad' + String.fromCharCode(0),
    'Elixir.Pleroma.Test:test ' + 'x'.repeat(4096), 'not an ExUnit case']) {
    const value = fixture(); value.report.inventory[0].id = id;
    assert.throws(() => derive(value), /invalid, excluded or duplicate owner/);
  }
});

test('wrong scopes schemas and digest representations are refused', () => {
  for (const patch of [{scope: 'ha'}, {schema: 2}, {sourceDigest: null}]) {
    const value = fixture(); Object.assign(value.report, patch);
    assert.throws(() => derive(value), /source identity or scope/);
  }
  const value = fixture(); value.options.sourceDigest = 'not a source digest';
  assert.throws(() => derive(value), /source identity or scope/);
});

test('oversized registration arrays are refused before traversing entries', () => {
  const value = fixture(); value.report.inventory = Array(65537).fill(null);
  assert.throws(() => derive(value), /case budget/);
});

/* end of qualification-case-contract.test.cjs */
