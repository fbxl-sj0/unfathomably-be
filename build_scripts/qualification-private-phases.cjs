/*
 * Project: Unfathomably private qualification
 * File: qualification-private-phases.cjs
 * Purpose: Read bounded private-launcher timing evidence without guessing totals.
 * Responsibilities: Phase order, completion, process status and timing bounds.
 * Does not prove test coverage, replace source receipts or authorize a release.
 */
'use strict';

const fs = require('node:fs');
const MAX_BYTES = 4096;
// The private namespace watchdog permits at most fifteen minutes per run.
const MAX_PHASE_US = 900000000;
const LAYOUTS = {
  combined: ['compile', 'guarded-tests'],
  split: ['compile', 'guard-marker', 'exunit'],
};

function decimal(value) {
  if (!/^(0|[1-9][0-9]{0,15})$/.test(value)) throw new Error('Invalid decimal phase field');
  const number = Number(value);
  if (!Number.isSafeInteger(number)) throw new Error('Unsafe decimal phase field');
  return number;
}

function parsePhaseTimings(text, layout = 'combined') {
  if (!Object.hasOwn(LAYOUTS, layout)) throw new Error('Unknown phase layout');
  if (typeof text !== 'string' || Buffer.byteLength(text) > MAX_BYTES) throw new Error('Timing evidence exceeds its bound');
  if (!text.endsWith('\n') || text.includes('\r')) throw new Error('Timing evidence is not complete LF text');
  const lines = text.slice(0, -1).split('\n');
  if (lines[0] !== 'schema\t1' || lines[1] !== 'phase\tstarted_us\tfinished_us\texit_status') throw new Error('Invalid phase schema or columns');
  const expected = LAYOUTS[layout];
  const rows = lines.slice(2);
  if (!rows.length || rows.length > expected.length) throw new Error('Invalid phase count');
  const phases = [];
  for (const [index, line] of rows.entries()) {
    const fields = line.split('\t');
    if (fields.length !== 4 || fields[0] !== expected[index]) throw new Error('Unexpected or duplicate phase');
    const startedUs = decimal(fields[1]);
    const finishedUs = decimal(fields[2]);
    const exitCode = decimal(fields[3]);
    if (!startedUs || finishedUs < startedUs || finishedUs - startedUs > MAX_PHASE_US) throw new Error('Invalid phase time window');
    if (exitCode > 255) throw new Error('Invalid phase process status');
    const previous = phases.at(-1);
    if (previous && (startedUs < previous.finishedUs || previous.exitCode !== 0)) throw new Error('Phase overlaps or follows a failed prerequisite');
    phases.push({ id: fields[0], startedUs, finishedUs, exitCode, elapsedMs: (finishedUs - startedUs) / 1000 });
  }
  const complete = phases.length === expected.length;
  return {
    schema: 1, layout, complete,
    passed: complete && phases.every(phase => phase.exitCode === 0),
    elapsedMs: (phases.at(-1).finishedUs - phases[0].startedUs) / 1000,
    phases,
  };
}

if (require.main === module) {
  try {
    const args = process.argv.slice(2);
    if (args.length < 1 || args.length > 2) throw new Error('usage: node qualification-private-phases.cjs TIMINGS [combined|split]');
    if (!fs.statSync(args[0]).isFile() || fs.statSync(args[0]).size > MAX_BYTES) throw new Error('Timing evidence exceeds its bound');
    const report = parsePhaseTimings(fs.readFileSync(args[0], 'utf8'), args[1] || 'combined');
    console.log(JSON.stringify(report));
    process.exitCode = report.passed ? 0 : 1;
  } catch (failure) {
    console.error(failure.message);
    process.exitCode = 1;
  }
}

module.exports = { parsePhaseTimings };
/* end of qualification-private-phases.cjs */
