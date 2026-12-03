/*
 * Project: Unfathomably federation qualification
 * File: qualification-coordination-participant.test.cjs
 * Purpose: Keep private participation assertions aligned with the actual UI.
 * Responsibilities: Confirmation labels, direct status identity and local links.
 * This file does not create browser sessions or replace the runtime workflow.
 */

'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const moduleFixture = { exports: {} };
const fakeRequire = (name) => {
  if (name === 'playwright') return { chromium: {} };
  if (name === 'fixture-contract') return { createNativeWorkflowAudit() {} };
  throw new Error(`Unexpected test import: ${name}`);
};
const source = fs.readFileSync(path.join(__dirname, 'unfathomably-coordination-workflow-browser.cjs'), 'utf8');
vm.runInNewContext(source, {
  module: moduleFixture,
  require: fakeRequire,
  process: { env: { NATIVE_WORKFLOW_CONTRACT: 'fixture-contract' } },
  URL,
  console,
});
const { participantConfirmation, requirePrivateResponse, conversationTarget } = moduleFixture.exports;

test('help offers use the current private-creation confirmation', () => {
  assert.equal(participantConfirmation('I can help'), 'Private help offer created.');
});

test('requests use the current private-creation confirmation', () => {
  assert.equal(participantConfirmation('Request this'), 'Private request created.');
});

test('other responses retain their own confirmation', () => {
  assert.equal(participantConfirmation('Respond'), 'Private response created.');
});

test('a direct response retains its identity', () => {
  const status = { id: '123', uri: 'https://local.example/objects/123', visibility: 'direct' };
  assert.equal(requirePrivateResponse(status), status);
});

for (const visibility of ['public', 'unlisted', 'private']) {
  test(`a ${visibility} response cannot satisfy the private workflow`, () => {
    assert.throws(() => requirePrivateResponse({ id: '123', uri: 'https://local.example/123', visibility }), /direct status/);
  });
}

test('a response without an identity is rejected', () => {
  assert.throws(() => requirePrivateResponse(null), /direct status/);
  assert.throws(() => requirePrivateResponse({ visibility: 'direct' }), /direct status/);
});

test('the conversation link opens a different local page', () => {
  assert.equal(conversationTarget('/posts/123', 'https://local.example/posts/source'), 'https://local.example/posts/123');
});

test('external conversation destinations are rejected', () => {
  assert.throws(() => conversationTarget('https://remote.example/posts/123', 'https://local.example/posts/source'), /new local conversation/);
  assert.throws(() => conversationTarget('javascript:alert(1)', 'https://local.example/posts/source'), /new local conversation/);
});

test('a missing or unchanged conversation destination is rejected', () => {
  assert.throws(() => conversationTarget('', 'https://local.example/posts/source'), /no destination/);
  assert.throws(() => conversationTarget('/posts/source', 'https://local.example/posts/source'), /new local conversation/);
});

/* end of qualification-coordination-participant.test.cjs */
