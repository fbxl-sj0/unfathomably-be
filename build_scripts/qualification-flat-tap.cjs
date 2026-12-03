/*
 * Project: Unfathomably qualification tooling
 * File: qualification-flat-tap.cjs
 * Purpose: validate real flat TAP produced by shell and portable test runners.
 * Responsibilities: independent expected cases, complete plans and no skipped work.
 * This file does not run tests or accept nested Node TAP as flat evidence.
 */
'use strict';

// The runner retains a bounded output tail. A truncated transcript must fail
// its plan comparison, not acquire fabricated summary counters to pass it.
const MAX_BYTES = 2 * 1024 * 1024;
const MAX_CASES = 10000;

function validateFlatTap(check, output) {
  const required = check.requiredCases;
  if (!Array.isArray(required) || required.length === 0 || required.length > MAX_CASES ||
      required.some(id => typeof id !== 'string' || id.length === 0 || id.length > 4096) ||
      new Set(required).size !== required.length) {
    throw new Error('Flat TAP requires independent, nonempty case registrations');
  }
  if (typeof output !== 'string' || Buffer.byteLength(output) > MAX_BYTES) {
    throw new Error('Flat TAP output is absent or exceeds its bound');
  }

  let plan = null;
  let header = false;
  const cases = [];
  for (const raw of output.split(/\r?\n/u)) {
    const line = raw.trimEnd();
    if (line === '' || line.startsWith('#')) continue;
    if (line === 'TAP version 13') {
      if (header || plan !== null || cases.length !== 0) throw new Error('Invalid flat TAP header');
      header = true;
      continue;
    }
    const planned = /^1\.\.(0|[1-9][0-9]*)$/u.exec(line);
    if (planned) {
      if (plan !== null) throw new Error('Duplicate flat TAP plan');
      plan = Number(planned[1]);
      if (!Number.isSafeInteger(plan) || plan === 0 || plan > MAX_CASES) {
        throw new Error('Empty or excessive flat TAP plan');
      }
      continue;
    }
    const record = /^(ok|not ok) ([1-9][0-9]*) - (.{1,4096})$/u.exec(line);
    if (!record || record[1] !== 'ok' || Number(record[2]) !== cases.length + 1 ||
        /#\s*(?:skip|todo)\b/iu.test(record[3]) || cases.includes(record[3])) {
      throw new Error('Failed, skipped, duplicate or malformed flat TAP record');
    }
    cases.push(record[3]);
    if (cases.length > MAX_CASES) throw new Error('Excessive flat TAP records');
  }
  if (plan === null || plan !== cases.length || cases.length < (check.minTests || 1) ||
      required.some(id => !cases.includes(id)) ||
      (check.exactCases && cases.some(id => !required.includes(id)))) {
    throw new Error('Incomplete or unregistered flat TAP coverage');
  }
  return { tests: cases.length, pass: cases.length, fail: 0,
    cancelled: 0, skipped: 0, todo: 0, cases };
}

module.exports = { validateFlatTap };
/* end of qualification-flat-tap.cjs */
