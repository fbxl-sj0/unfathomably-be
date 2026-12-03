/*
 * Unfathomably NodeBB request-boundary qualification
 * File: qualification-nodebb-request-allowlist.cjs
 * Purpose: Run the generated plugin against the pinned stock initialization.
 * Responsibilities: preserve exact approved hosts without weakening private
 * address rejection or mutating the Set supplied by the caller.
 * This file does not make requests, initialize a database or patch peer source.
 */

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');

const harness = fs.readFileSync(process.argv[2], 'utf8').replace(/\r\n/g, '\n');
const root = process.argv[3] || '/usr/src/app';
const marker = 'cat >"$WORK_DIR/nodebb-plugin-smoke-allowlist/library.js" <<\'EOF\'\n';
const start = harness.indexOf(marker);
assert.notEqual(start, -1, 'generated NodeBB plugin missing');
const end = harness.indexOf('\nEOF', start + marker.length);
assert.notEqual(end, -1, 'plugin heredoc terminator missing');
const library = harness.slice(start + marker.length, end);
const callback = library.match(/^exports\.allowSmokeHosts = [\s\S]*?^};/m)?.[0];
assert.ok(callback, 'allowlist callback missing');

const plugin = {};
vm.runInNewContext(callback, {
  exports: plugin,
  Set,
  process: { env: { NODEBB_SMOKE_ALLOW_HOSTS: 'smoke-a,smoke-b,nodebb-smoke' } },
  installFetchRewrite: () => {},
  installRequestRewrite: () => {},
});

const source = fs.readFileSync(path.join(root, 'src/request.js'), 'utf8');
const init = source.match(/^async function init\(\) {[\s\S]*?^}/m)?.[0];
const check = source.match(/^async function check\(url\) {[\s\S]*?^}/m)?.[0];
assert.ok(init && check, 'stock request initialization missing');
const ssrf = require(path.join(root, 'src/ssrf.js'));
ssrf.allowList.clear();
ssrf.allowList.add('existing-approved.example');
const request = { exports: {} };
vm.runInNewContext(`let initialized = false;\n${init}\n${check}\nmodule.exports = { check };`, {
  module: request,
  Set,
  URL,
  allowList: ssrf.allowList,
  nconf: { get: () => ({ hostname: 'nodebb-smoke' }) },
  plugins: { hooks: { fire: async (_name, payload) => plugin.allowSmokeHosts(payload) } },
  checkHostname: async (host) => {
    // The fake Docker names resolve privately in the live lane. Avoid DNS in
    // this offline test; literal-address cases below use the real stock guard.
    if (host === 'smoke-a' || host === 'smoke-b') return { ok: false };
    return ssrf.checkHostname(host);
  },
});

(async () => {
  let cases = 0;
  for (const host of ['smoke-a', 'smoke-b', 'nodebb-smoke', 'existing-approved.example']) {
    assert.equal((await request.exports.check(`http://${host}/actor`)).ok, true, `${host} lost during stock initialization`);
    cases += 1;
  }
  for (const host of ['127.0.0.1', '169.254.169.254', '[::1]']) {
    assert.equal((await request.exports.check(`http://${host}/actor`)).ok, false, `${host} must remain blocked`);
    cases += 1;
  }
  const incoming = new Set(['retained.example']);
  const result = await plugin.allowSmokeHosts({ allowed: incoming, sentinel: true });
  assert.notEqual(result.allowed, incoming);
  assert.deepEqual([...incoming], ['retained.example']);
  assert.equal(result.sentinel, true);
  assert.equal(result.allowed.has('smoke-a'), true);
  cases += 1;
  assert.equal(await plugin.allowSmokeHosts(null), null);
  const malformed = { allowed: { add() {} } };
  assert.equal(await plugin.allowSmokeHosts(malformed), malformed);
  cases += 1;
  console.log(`NODEBB_REQUEST_ALLOWLIST_TEST_RESULT cases=${cases} failures=0`);
})().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});

/* end of qualification-nodebb-request-allowlist.cjs */
