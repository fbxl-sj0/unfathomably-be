/*
 * Project: Unfathomably native browser qualification
 * File: unfathomably-native-workflow-contract.test.cjs
 * Purpose: Prove browser signal hooks cannot silently omit failures.
 * Responsibilities: Warning/error types, WebSocket failures and allowances.
 * This file does not open a browser or claim a completed human workflow.
 */
'use strict';

const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const { test } = require('node:test');

const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_TEST_CONTRACT || './unfathomably-native-workflow-contract.cjs');

const fixture = () => {
  const page = new EventEmitter();
  page.locator = () => ({});
  page.addInitScript = async () => undefined;
  const audit = createNativeWorkflowAudit(page, 'fixture');
  return { page, audit };
};

const consoleMessage = (type, text) => ({ type: () => type, text: () => text, location: () => ({}) });

const qualifyDirectTask = async (platform, task, instrument) => {
  const locator = {
    count: async () => 1,
    isVisible: async () => true,
    evaluateAll: async (_callback, options) => {
      if (options?.operation === 'inspect-instrument-shape') {
        return {
          buttonCount: 2,
          controlCount: 3,
          fileInputCount: 0,
          imageCount: 0,
          mapSurfaceCount: 0,
          mediaCount: 0,
          visualSurfaceCount: 0,
        };
      }
      return [];
    },
  };
  const page = new EventEmitter();
  page.locator = () => locator;
  page.addInitScript = async () => undefined;
  page.evaluate = async () => 2;
  const audit = createNativeWorkflowAudit(page, platform);
  await audit.requireNaturalInstrument(instrument, locator);
  await audit.directPass(task);
};

const failures = (audit) => {
  // This deliberately incomplete fake page has no direct interaction. Test
  // only additional hook diagnostics; never turn it into a passing workflow.
  try {
    audit.finish([]);
  } catch (error) {
    assert.match(error.message, /missing direct manipulation/);
    return error.message;
  }
  assert.fail('An uncompleted fixture workflow must not pass');
};

test('records browser console warnings as audit failures', () => {
  const { page, audit } = fixture();
  page.emit('console', consoleMessage('warning', 'A real renderer warning'));
  assert.match(failures(audit), /console warning: A real renderer warning/);
});

test('records WebSocket errors even when another stream can still update', () => {
  const { page, audit } = fixture();
  const socket = new EventEmitter();
  socket.url = () => 'wss://smoke.test/api/v1/streaming';
  page.emit('websocket', socket);
  socket.emit('framereceived', { payload: JSON.stringify({ event: 'update' }) });
  socket.emit('socketerror', 'handshake refused');
  assert.match(failures(audit), /WebSocket error: wss:\/\/smoke\.test\/api\/v1\/streaming: handshake refused/);
});

test('does not mistake ordinary console logging for a warning', () => {
  const { page, audit } = fixture();
  page.emit('console', consoleMessage('log', 'A progress message'));
  assert.doesNotMatch(failures(audit), /console (?:warning|error)/);
});

test('retains ordinary console error capture', () => {
  const { page, audit } = fixture();
  page.emit('console', consoleMessage('error', 'A real renderer error'));
  assert.match(failures(audit), /console error: A real renderer error/);
});

test('permits only the explicitly expected single error', () => {
  const { page, audit } = fixture();
  audit.allowConsoleErrorOnce('Expected injected conflict');
  page.emit('console', consoleMessage('error', 'Expected injected conflict'));
  page.emit('console', consoleMessage('error', 'Expected injected conflict'));
  assert.match(failures(audit), /console error: Expected injected conflict/);
});

test('cannot suppress a warning with an error-only allowance', () => {
  const { page, audit } = fixture();
  audit.allowConsoleErrorOnce('Expected injected conflict');
  page.emit('console', consoleMessage('warning', 'Expected injected conflict'));
  page.emit('console', consoleMessage('error', 'Expected injected conflict'));
  const message = failures(audit);
  assert.match(message, /console warning: Expected injected conflict/);
  assert.doesNotMatch(message, /console error: Expected injected conflict/);
});

test('retains uncaught page exception capture', () => {
  const { page, audit } = fixture();
  page.emit('pageerror', new Error('Fatal renderer failure'));
  assert.match(failures(audit), /page exception: Error: Fatal renderer failure/);
});

test('retains backend HTTP 5xx capture', () => {
  const { page, audit } = fixture();
  page.emit('response', { status: () => 500, request: () => ({ method: () => 'GET' }), url: () => 'https://smoke.test/api/v1/statuses' });
  assert.match(failures(audit), /HTTP 5xx: 500 GET https:\/\/smoke\.test\/api\/v1\/statuses/);
});

test('retains unexpected request transport failure capture', () => {
  const { page, audit } = fixture();
  page.emit('requestfailed', { failure: () => ({ errorText: 'net::ERR_CONNECTION_CLOSED' }), method: () => 'GET', url: () => 'https://smoke.test/api/v1/statuses' });
  assert.match(failures(audit), /request failed: GET.*ERR_CONNECTION_CLOSED/);
});

test('accepts direct topic publishing in a followed Discourse category', async () => {
  await assert.doesNotReject(() => qualifyDirectTask(
    'discourse', 'publish-topic-in-followed-category', 'topic composer',
  ));
});

test('accepts direct replies in a Discourse category topic', async () => {
  await assert.doesNotReject(() => qualifyDirectTask(
    'discourse', 'reply-in-category-topic', 'topic discussion',
  ));
});

test('accepts private participant actions on Bonfire ValueFlows items', async () => {
  await assert.doesNotReject(() => qualifyDirectTask(
    'bonfire-valueflows',
    'respond-to-coordination-item-with-natural-action',
    'coordination participant action',
  ));
});

/* end of unfathomably-native-workflow-contract.test.cjs */
