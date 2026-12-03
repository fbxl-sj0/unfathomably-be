/*
 * Project: Unfathomably federation qualification
 * File: qualification-nodebb-private-workers.test.cjs
 * Purpose: Exercise private host initialization against stock NodeBB SSRF code.
 * Responsibilities: check main/worker inheritance and reject broad allowances.
 * This file does not send activities, change peer code or initialize databases.
 */

'use strict';

const assert = require('node:assert/strict');
const { spawnSync } = require('node:child_process');

const preload = process.argv[2];
assert.ok(preload, 'preload path is required');
const env = { ...process.env };
delete env.CI;
delete env.NODE_OPTIONS;
delete env.NODEBB_SMOKE_PRIVATE_TLS;
delete env.NODEBB_PUBLIC_ORIGINS;
delete env.NODEBB_SMOKE_ALLOW_HOSTS;

const approved = ['smoke-a.test', 'smoke-b.test', 'nodebb-smoke.test'];
const privateEnv = {
  NODEBB_SMOKE_PRIVATE_TLS: '1',
  NODEBB_PUBLIC_ORIGINS: '0',
  NODEBB_SMOKE_ALLOW_HOSTS: approved.join(','),
  NODE_OPTIONS: `--require=${preload}`,
};
const checkSource = `
const assert = require('node:assert/strict');
const ssrf = require('/usr/src/app/src/ssrf.js');
(async () => {
  for (const host of ['smoke-a.test', 'smoke-b.test', 'nodebb-smoke.test']) {
    assert.equal((await ssrf.check('https://' + host + '/inbox')).ok, true);
  }
  for (const host of ['127.0.0.1', '169.254.169.254', '[::1]']) {
    assert.equal((await ssrf.check('https://' + host + '/inbox')).ok, false);
  }
  assert.equal(ssrf.allowList.has('unapproved.test'), false);
})().then(() => {
  const { parentPort } = require('node:worker_threads');
  if (parentPort) parentPort.postMessage('checked');
}).catch(error => { console.error(error); process.exitCode = 1; });
`;

function run(source, extra = {}) {
  return spawnSync(process.execPath, ['-e', source], {
    env: { ...env, ...extra }, encoding: 'utf8', timeout: 20000,
  });
}

let cases = 0;
let result = run(checkSource, privateEnv);
assert.equal(result.status, 0, result.stderr);
cases += 7;

const workerSource = `
const { Worker } = require('node:worker_threads');
const worker = new Worker(${JSON.stringify(checkSource)}, { eval: true });
let checked = false;
worker.on('message', message => { checked = message === 'checked'; });
worker.on('error', error => { console.error(error); process.exitCode = 1; });
worker.on('exit', code => { if (code !== 0 || !checked) process.exitCode = 1; });
`;
result = run(workerSource, privateEnv);
assert.equal(result.status, 0, result.stderr);
cases += 7;

for (const extra of [
  { NODEBB_PUBLIC_ORIGINS: '1' },
  { NODEBB_SMOKE_ALLOW_HOSTS: 'smoke-a.test,smoke-b.test,127.0.0.1' },
  { NODEBB_SMOKE_ALLOW_HOSTS: 'smoke-a.test,smoke-b.test,public.example.org' },
  { NODEBB_SMOKE_ALLOW_HOSTS: 'smoke-a.test,smoke-a.test,nodebb-smoke.test' },
  { NODEBB_SMOKE_ALLOW_HOSTS: 'smoke-a.test,smoke-b.test,nodebb-smoke.test,extra.test' },
]) {
  result = run('process.exit(0)', { ...privateEnv, ...extra });
  assert.notEqual(result.status, 0, 'invalid private allowance was accepted');
  assert.match(result.stderr, /Private NodeBB/);
  cases += 1;
}

result = run(`
const assert = require('node:assert/strict');
assert.equal(require('/usr/src/app/src/ssrf.js').allowList.size, 0);
`, { NODE_OPTIONS: `--require=${preload}` });
assert.equal(result.status, 0, result.stderr);
cases += 1;
console.log(`NODEBB_PRIVATE_WORKER_RESULT cases=${cases} failures=0`);

/* end of qualification-nodebb-private-workers.test.cjs */
