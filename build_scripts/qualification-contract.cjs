/*
 * Project: Unfathomably qualification tooling
 * File: qualification-contract.cjs
 * Purpose: Resolve independently owned expectations for qualification suites.
 * Responsibilities: Bounded inventories, exact coverage and input ownership.
 * Does not generate expectations from a child report or declare release readiness.
 */
'use strict';

const fs = require('node:fs');

const ID = /^[a-z][a-z0-9._-]{0,63}$/;
const TYPES = new Set(['cases', 'tap', 'vitest', 'browser']);
// These limits keep malformed manifests bounded while allowing large suites.
const MAX_BYTES = 2 * 1024 * 1024;
const MAX_SUITES = 256;
const MAX_CASES = 10000;
const MAX_OBSERVATION = 12 * 60 * 60 * 1000;
const FIELDS = new Set(['id', 'type', 'cases', 'files', 'routes', 'nodes', 'authenticated', 'observationMs']);

function names(values, field, optional = false) {
  if (optional && values === undefined) return [];
  if (!Array.isArray(values) || values.length === 0 || values.length > MAX_CASES ||
      values.some(value => typeof value !== 'string' || value.length === 0 || value.length > 4096)) {
    throw new Error('Invalid inventory ' + field);
  }
  if (new Set(values).size !== values.length) throw new Error('Duplicate inventory ' + field);
  return values;
}

function validateInventory(inventory) {
  if (!inventory || inventory.schema !== 1 || !Array.isArray(inventory.suites) ||
      inventory.suites.length === 0 || inventory.suites.length > MAX_SUITES) {
    throw new Error('Invalid or empty coverage inventory');
  }
  const suites = new Map();
  for (const suite of inventory.suites) {
    if (!suite || typeof suite.id !== 'string' || !ID.test(suite.id) || suites.has(suite.id) || !TYPES.has(suite.type)) {
      throw new Error('Invalid, duplicate or unsupported inventory suite');
    }
    if (Object.keys(suite).some(key => !FIELDS.has(key))) throw new Error('Unknown inventory suite field');
    if (suite.type === 'browser') {
      names(suite.routes, 'routes');
      names(suite.nodes, 'nodes');
      if (typeof suite.authenticated !== 'boolean' || !Number.isInteger(suite.observationMs) ||
          suite.observationMs < 1000 || suite.observationMs > MAX_OBSERVATION) {
        throw new Error('Browser inventory requires authentication and an observation duration');
      }
      if (suite.cases !== undefined || suite.files !== undefined) throw new Error('Browser inventory uses routes, not test cases');
    } else {
      names(suite.cases, 'cases');
      const files = names(suite.files, 'files', true);
      if (files.some(file => file.startsWith('/') || /^[a-z]:/i.test(file) ||
          file.includes('\\') || file.split('/').some(part => part === '' || part === '.' || part === '..'))) {
        throw new Error('Inventory files must be normalized relative paths');
      }
      if (files.length && suite.type !== 'cases') throw new Error('File inventory requires structured case registration');
      if (['routes', 'nodes', 'authenticated', 'observationMs'].some(key => suite[key] !== undefined)) {
        throw new Error('Test inventory contains browser fields');
      }
    }
    suites.set(suite.id, suite);
  }
  return suites;
}

function reference(check) {
  const inventory = check.inventory;
  if (!inventory || typeof inventory.root !== 'string' || !ID.test(inventory.root) ||
      typeof inventory.path !== 'string' || inventory.path.length === 0 ||
      typeof inventory.suite !== 'string' || !ID.test(inventory.suite) ||
      Object.keys(inventory).some(key => !['root', 'path', 'suite'].includes(key))) {
    throw new Error('Invalid coverage inventory reference');
  }
  return inventory;
}

/* Expectations are inputs even when the job author omitted a manual input entry. */
function contractInputs(job) {
  const inputs = [];
  const seen = new Set();
  for (const check of job.checks || []) {
    if (check.inventory === undefined) continue;
    const item = reference(check);
    const key = item.root + '/' + item.path;
    if (!seen.has(key)) {
      inputs.push({ root: item.root, path: item.path });
      seen.add(key);
    }
  }
  return inputs;
}

function retains(actual, required, field) {
  if (actual === undefined) return;
  if (!Array.isArray(actual) || actual.some(value => !required.includes(value))) {
    throw new Error('Inline ' + field + ' requirements are missing from the inventory');
  }
}

function resolveContract(check, roots, ownedPath) {
  if (check.inventory === undefined) return check;
  const spec = reference(check);
  if (!roots || !Object.hasOwn(roots, spec.root)) throw new Error('Unknown coverage inventory root');
  const file = ownedPath(roots[spec.root], spec.path);
  const stat = fs.statSync(file);
  if (!stat.isFile() || stat.size > MAX_BYTES) throw new Error('Coverage inventory is not a bounded regular file');
  const suites = validateInventory(JSON.parse(fs.readFileSync(file, 'utf8')));
  const suite = suites.get(spec.suite);
  if (!suite || suite.type !== check.type) throw new Error('Coverage inventory suite is absent or has the wrong evidence type');
  if (suite.type === 'browser') {
    retains(check.routes, suite.routes, 'route');
    retains(check.nodes, suite.nodes, 'node');
    if (check.authenticated !== undefined && check.authenticated !== suite.authenticated) {
      throw new Error('Inline authentication conflicts with the inventory');
    }
    return { ...check, routes: suite.routes, nodes: suite.nodes,
      authenticated: suite.authenticated,
      observationMs: Math.max(check.observationMs || 0, suite.observationMs), exactCases: true };
  }
  retains(check.requiredCases, suite.cases, 'case');
  retains(check.requiredFiles, suite.files || [], 'file');
  return { ...check, requiredCases: suite.cases, requiredFiles: suite.files,
    minTests: Math.max(check.minTests || 1, suite.cases.length), exactCases: true };
}

module.exports = { validateInventory, contractInputs, resolveContract };
/* end of qualification-contract.cjs */
