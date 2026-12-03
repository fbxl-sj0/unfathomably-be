/*
 * Project: Unfathomably private qualification
 * File: qualification-case-contract.cjs
 * Purpose: Derive an exact case contract from source-bound ExUnit registration.
 * Responsibilities: Validate source identity, file coverage and bounded case inventories.
 * Does not infer test outcomes, evaluate source code or run tests and services.
 */
'use strict';

// Match the selector's file count and total-read budgets. A separate case
// ceiling supports large suites without allowing an unbounded saved report.
const MAX_FILES = 256;
const MAX_CASES = 65536;
const MAX_CASE_ID_BYTES = 4096;
const MAX_INVENTORY_BYTES = 16777216;

function text(value, limit) {
  return typeof value === 'string' && value.length > 0 &&
    Buffer.byteLength(value) <= limit && Buffer.from(value).toString('utf8') === value &&
    !/[\u0000-\u001f\u007f]/.test(value);
}

function testFile(value) {
  return text(value, MAX_CASE_ID_BYTES) && /^test\/[A-Za-z0-9_/.\-]+\.exs$/.test(value) &&
    value.split('/').every(part => part !== '' && part !== '.' && part !== '..');
}

function compare(left, right) {
  // Do not make the contract depend on host locale or ICU version.
  return left < right ? -1 : left > right ? 1 : 0;
}

function deriveCaseContract(report, options) {
  if (!report || report.schema !== 1 || report.scope !== 'unit' || !options ||
      !/^[a-f0-9]{64}$/.test(options.sourceDigest || '') ||
      report.sourceDigest !== options.sourceDigest) {
    throw new Error('Registration source identity or scope is invalid');
  }

  const files = options.files;
  if (!Array.isArray(files) || files.length < 1 || files.length > MAX_FILES ||
      files.some(file => !testFile(file)) || new Set(files).size !== files.length) {
    throw new Error('Registration requires distinct bounded owned test files');
  }

  const expected = options.expectedCounts;
  if (!expected || Object.keys(expected).length !== files.length ||
      files.some(file => !Object.hasOwn(expected, file) ||
        !Number.isSafeInteger(expected[file]) || expected[file] < 1)) {
    throw new Error('Registration requires an explicit count for every owned file');
  }

  const inventory = report.inventory;
  if (!Array.isArray(inventory) || inventory.length < 1 || inventory.length > MAX_CASES) {
    throw new Error('Registration inventory is missing or exceeds its case budget');
  }

  const allowed = new Set(files);
  const counts = new Map(files.map(file => [file, 0]));
  const ids = new Set();
  const cases = [];
  let bytes = 0;

  // inventory is compiled before ExUnit executes the cases. report.cases is
  // deliberately not read: outcomes cannot define their own required scope.
  for (const entry of inventory) {
    if (!entry || !text(entry.id, MAX_CASE_ID_BYTES) ||
        !/^Elixir\.[A-Za-z0-9_.]+:test .+$/u.test(entry.id) ||
        !testFile(entry.file) || !allowed.has(entry.file) ||
        entry.selected !== true || entry.exclusion !== null || ids.has(entry.id)) {
      throw new Error('Registration contains an invalid, excluded or duplicate owner');
    }
    bytes += Buffer.byteLength(entry.id) + Buffer.byteLength(entry.file);
    if (bytes > MAX_INVENTORY_BYTES) {
      throw new Error('Registration inventory exceeds its byte budget');
    }
    ids.add(entry.id);
    counts.set(entry.file, counts.get(entry.file) + 1);
    cases.push({id: entry.id, file: entry.file});
  }

  if (files.some(file => counts.get(file) !== expected[file])) {
    throw new Error('Registration does not match the explicit per-file case counts');
  }

  return {
    schema: 1,
    basis: 'compiled_before_run_registration_inventory',
    sourceDigest: options.sourceDigest,
    files: [...files].sort(compare),
    cases: cases.sort((left, right) => compare(left.id, right.id)),
    caseCounts: Object.fromEntries([...counts].sort(([left], [right]) => compare(left, right)))
  };
}

module.exports = {deriveCaseContract};
/* end of qualification-case-contract.cjs */
