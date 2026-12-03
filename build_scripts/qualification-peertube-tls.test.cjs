/*
 * Unfathomably PeerTube browser qualification
 * File: qualification-peertube-tls.test.cjs
 * Exercise the actual TLS option function without starting a browser or peer.
 * This file does not replace the full runtime certificate-verification gate.
 */
'use strict';
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');
const source = fs.readFileSync(path.join(__dirname, 'unfathomably-peertube-workflow-browser.cjs'), 'utf8');
const match = source.match(/function browserTlsOptions\(value = '0'\) \{[\s\S]*?\n\}/);
assert.ok(match, 'The browser TLS options must be a separately testable function');
const options = vm.runInNewContext(`(${match[0]})`);

test('public mode retains certificate verification', () => {
  const value = JSON.parse(JSON.stringify(options('1')));
  assert.deepEqual(value.launch.args, []);
  assert.equal(value.context.ignoreHTTPSErrors, false);
});
test('private mode preserves the existing isolated-CA browser behavior', () => {
  const value = JSON.parse(JSON.stringify(options('0')));
  assert.deepEqual(value.launch.args, ['--ignore-certificate-errors']);
  assert.equal(value.context.ignoreHTTPSErrors, true);
});
for (const value of ['2', 'true', '', '1 --ignore-certificate-errors']) {
  test(`rejects invalid mode ${JSON.stringify(value)}`, () => {
    assert.throws(() => options(value), /must be 0 or 1/);
  });
}
test('the driver uses the tested launch and context options', () => {
  assert.match(source, /chromium\.launch\(tlsOptions\.launch\)/);
  assert.match(source, /browser\.newContext\(tlsOptions\.context\)/);
});
/* end of qualification-peertube-tls.test.cjs */
