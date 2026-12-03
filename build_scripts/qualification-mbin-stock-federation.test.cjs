/*
 * Unfathomably federation qualification
 * File: qualification-mbin-stock-federation.test.cjs
 * Purpose: Verify that the MBin federation smoke uses an official peer image.
 * Responsibilities: Guard image provenance, peer source mounts and QA tokens.
 * This file does not build images, contact peers or run federation workflows.
 */

'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const { test } = require('node:test');

const source = fs.readFileSync(path.join(__dirname, 'unfathomably-mbin-smoke.sh'), 'utf8');

test('does not mount or rewrite MBin application code', () => {
  const forbidden = [
    '/app/src/',
    '/app/vendor/',
    'patch_file(',
    'Dockerfile.mbin-smoke',
    'MBIN_REBUILD',
    'MBIN_SMOKE_ALLOW_PRIVATE',
    'NoPrivateNetworkHttpClient',
  ];

  for (const entry of forbidden) {
    assert.ok(!source.includes(entry), 'The stock peer must not use ' + entry);
  }
});

test('requires a preloaded official MBin image digest', () => {
  const defaultImage = source.split('\n').find((line) => line.startsWith('MBIN_IMAGE='));
  assert.ok(defaultImage, 'The default MBin image must be declared');
  const officialDefault = /^MBIN_IMAGE="\$\{MBIN_IMAGE:-ghcr\.io\/mbinorg\/mbin@sha256:[a-f0-9]{64}\}"$/;
  assert.ok(officialDefault.test(defaultImage), 'The default MBin image must be an official digest');
  // Match the released linux/amd64 artifact exercised by the public HTTPS lane.
  const releasedDigest = 'sha256:ca2df3cdf09b646f724072cca7e52d05383fc42ef7285dd1ae5a12913897b600';
  assert.ok(defaultImage.endsWith('@' + releasedDigest + '}"'));
  assert.ok(source.includes('docker image inspect "$MBIN_IMAGE"'), 'The image must be preloaded');
});

test('imports remote objects through the stock search API', () => {
  assert.ok(source.includes('mbin_get_auth "/api/search/v2?onlyAP=true&q=$(urlencode "$uri")"'));
  assert.ok(!source.includes('bin/console mbin:ap:import'));
});

test('retains issued QA tokens privately without printing the response', () => {
  assert.ok(source.includes('mktemp "$WORK_DIR/mbin-oauth-token.XXXXXX"'));
  assert.ok(source.includes('mv -f "$token_receipt" "$WORK_DIR/mbin-oauth-token.json"'));
  assert.ok(source.includes('printf \'%s\\n\' "$token_json" >"$token_receipt"'));
});

/* end of qualification-mbin-stock-federation.test.cjs */
