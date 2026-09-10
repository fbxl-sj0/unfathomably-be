/*
 * Project: Unfathomably federation smoke tests
 * ------------------------------------------------------------
 *
 * File: unfathomably-native-workflow-contract-test.cjs
 *
 * Purpose:
 *
 *   Prove that a specialized browser lane cannot claim direct manipulation
 *   without first exposing the familiar domain instrument to the user.
 *
 * Responsibilities:
 *
 *   * reject a direct task with no visible natural instrument
 *   * reject hidden and platform-mismatched instruments
 *   * reject decorative instruments that receive no user interaction
 *   * reject protocol notation exposed as a primary input
 *   * accept an interacted-with instrument paired with its allowed task
 *   * verify that machine-readable evidence includes interaction counts
 *
 * This file intentionally does NOT launch a browser or replace stock-peer
 * workflow tests.
 */

'use strict';

const assert = require('node:assert/strict');

const {
  createNativeWorkflowAudit,
} = require('./unfathomably-native-workflow-contract.cjs');

const fakeInteractionLedger = new Map();

const fakeLocator = (visible, options = {}) => {
  let interactions = options.interactions || 0;

  return {
    count: async () => 1,
    evaluateAll: async (_callback, request) => {
      if (request.operation === 'scan-protocol-fields') return options.protocolFields || [];
      if (request.operation === 'inspect-instrument-shape') {
        return {
          buttonCount: options.buttonCount ?? 64,
          controlCount: options.controlCount ?? 4,
          fileInputCount: options.fileInputCount ?? 0,
          imageCount: options.imageCount ?? 1,
          mapSurfaceCount: options.mapSurfaceCount ?? 1,
          mediaCount: options.mediaCount ?? 1,
          visualSurfaceCount: options.visualSurfaceCount ?? 1,
        };
      }
      if (request.operation === 'confirm-instrument-surface') {
        return {
          imageCount: options.imageCount ?? 1,
          mapSurfaceCount: options.mapSurfaceCount ?? 1,
          mediaCount: options.mediaCount ?? 1,
          visualSurfaceCount: options.visualSurfaceCount ?? 1,
        };
      }
      if (request.operation === 'install-interaction-probe') {
        fakeInteractionLedger.set(request.instrumentName, interactions);
      }
      if (request.operation === 'read-interactions') return interactions;
      if (request.operation === 'reset-interactions') {
        interactions = 0;
        fakeInteractionLedger.set(request.instrumentName, 0);
      }
      return undefined;
    },
    isVisible: async () => visible,
    toString: () => 'fake natural instrument',
  };
};
const fakePage = (protocolFields = []) => {
  const listeners = new Map();
  const mainFrame = {};
  fakeInteractionLedger.clear();

  return {
    addInitScript: async () => undefined,
    emit: (event, payload) => {
      for (const listener of listeners.get(event) || []) listener(payload);
    },
    locator: () => fakeLocator(true, { protocolFields }),
    mainFrame: () => mainFrame,
    on: (event, listener) => {
      const registered = listeners.get(event) || [];
      registered.push(listener);
      listeners.set(event, registered);
    },
    evaluate: async (_callback, request) => {
      if (request.operation === 'read-interactions') {
        return fakeInteractionLedger.get(request.instrumentName) || 0;
      }
      if (request.operation === 'reset-interactions') {
        fakeInteractionLedger.set(request.instrumentName, 0);
      }
      return undefined;
    },
  };
};

const fakeSocket = () => {
  const listeners = new Map();

  return {
    emit: (event, payload) => {
      for (const listener of listeners.get(event) || []) listener(payload);
    },
    on: (event, listener) => {
      const registered = listeners.get(event) || [];
      registered.push(listener);
      listeners.set(event, registered);
    },
    url: () => 'wss://social.example/api/v1/streaming/user',
  };
};

const main = async () => {
  const missing = createNativeWorkflowAudit(fakePage(), 'castling');
  await assert.rejects(
    missing.directPass('select-legal-move-on-board'),
    /did not expose its chess board/,
  );

  const hidden = createNativeWorkflowAudit(fakePage(), 'castling');
  await assert.rejects(
    hidden.requireNaturalInstrument('chess board', fakeLocator(false)),
    /chess board is not visible/,
  );

  const incompleteBoard = createNativeWorkflowAudit(fakePage(), 'castling');
  await assert.rejects(
    incompleteBoard.requireNaturalInstrument('chess board', fakeLocator(true, { buttonCount: 63 })),
    /required direct-manipulation buttons/,
  );

  const mismatched = createNativeWorkflowAudit(fakePage(), 'bookwyrm');
  await assert.rejects(
    mismatched.requireNaturalInstrument('chess board', fakeLocator(true)),
    /Unrecognized natural instrument for bookwyrm/,
  );

  const decorative = createNativeWorkflowAudit(fakePage(), 'castling');
  await decorative.requireNaturalInstrument('chess board', fakeLocator(true));
  await assert.rejects(
    decorative.directPass('select-legal-move-on-board'),
    /recorded no user interaction/,
  );

  const protocolShaped = createNativeWorkflowAudit(fakePage(), 'castling');
  await assert.rejects(
    protocolShaped.requireNaturalInstrument('chess board', fakeLocator(true, { protocolFields: ['FEN position'] })),
    /exposes protocol or storage fields/,
  );

  const pageWideProtocolField = createNativeWorkflowAudit(fakePage(['From square']), 'castling');
  await assert.rejects(
    pageWideProtocolField.requireNaturalInstrument('chess board', fakeLocator(true)),
    /exposes protocol or storage fields/,
  );

  const misclassified = createNativeWorkflowAudit(fakePage(), 'castling');
  await misclassified.requireNaturalInstrument('player chooser', fakeLocator(true, { interactions: 1 }));
  await misclassified.directPass('choose-opponent-and-send-challenge');
  misclassified.pass('select-legal-move-on-board');
  assert.throws(
    () => misclassified.finish([
      'choose-opponent-and-send-challenge',
      'select-legal-move-on-board',
    ]),
    /missing direct-manipulation evidence/,
  );

  const omitted = createNativeWorkflowAudit(fakePage(), 'castling');
  await omitted.requireNaturalInstrument('chess board', fakeLocator(true, { interactions: 2 }));
  await omitted.directPass('select-legal-move-on-board');
  assert.throws(
    () => omitted.finish(['inspect-game']),
    /direct manipulation omitted from required tasks/,
  );

  const owncastPlayer = createNativeWorkflowAudit(fakePage(), 'owncast');
  await owncastPlayer.requireNaturalInstrument('live video player', fakeLocator(true, { interactions: 1 }));
  await owncastPlayer.directPass('play-in-local-player');
  owncastPlayer.finish(['play-in-local-player']);

  const missingPlayerSurface = createNativeWorkflowAudit(fakePage(), 'owncast');
  await missingPlayerSurface.requireNaturalInstrument(
    'live video player',
    fakeLocator(true, { interactions: 1, mediaCount: 0 }),
  );
  await assert.rejects(
    missingPlayerSurface.directPass('play-in-local-player'),
    /working surface/,
  );

  const singleFieldEditor = createNativeWorkflowAudit(fakePage(), 'peertube');
  await assert.rejects(
    singleFieldEditor.requireNaturalInstrument(
      'video upload editor',
      fakeLocator(true, { controlCount: 1, fileInputCount: 1, interactions: 1 }),
    ),
    /complete multi-control editor/,
  );

  const filelessEditor = createNativeWorkflowAudit(fakePage(), 'peertube');
  await assert.rejects(
    filelessEditor.requireNaturalInstrument(
      'video upload editor',
      fakeLocator(true, { controlCount: 3, interactions: 1 }),
    ),
    /must contain its file chooser/,
  );

  const streamPage = fakePage();
  const streamAudit = createNativeWorkflowAudit(streamPage, 'castling');
  const checkpoint = streamAudit.streamCheckpoint();
  const socket = fakeSocket();
  streamPage.emit('websocket', socket);
  socket.emit('framereceived', {
    payload: JSON.stringify({ event: 'update', payload: JSON.stringify({ id: '42' }) }),
  });
  await streamAudit.requireStreamUpdate(checkpoint, 'opponent move', 100);

  const deleteStreamPage = fakePage();
  const deleteStreamAudit = createNativeWorkflowAudit(deleteStreamPage, 'mobilizon');
  const deleteCheckpoint = deleteStreamAudit.streamCheckpoint();
  const deleteSocket = fakeSocket();
  deleteStreamPage.emit('websocket', deleteSocket);
  deleteSocket.emit('framereceived', {
    payload: JSON.stringify({ event: 'delete', payload: '42' }),
  });
  await deleteStreamAudit.requireStreamUpdate(deleteCheckpoint, 'deleted event', 100);

  const evidence = [];
  const originalError = console.error;
  console.error = (line) => evidence.push(String(line));

  try {
    const valid = createNativeWorkflowAudit(fakePage(), 'castling');
    await valid.requireNaturalInstrument('chess board', fakeLocator(true, { interactions: 2 }));
    await valid.directPass('select-legal-move-on-board');
    valid.finish(['select-legal-move-on-board']);
  } finally {
    console.error = originalError;
  }

  assert.ok(evidence.some(line => line.includes('NATIVE_WORKFLOW_NATURAL_INSTRUMENT')));
  assert.ok(evidence.some(line => line.includes('natural_instruments=1')));
  assert.ok(evidence.some(line => line.includes('instrument_interactions=2')));
  assert.ok(evidence.some(line => line.includes('websocket_connections=0')));
  assert.ok(evidence.some(line => line.includes('stream_update_events=0')));
  process.stdout.write('Native workflow contract self-test passed.\n');
};

main().catch((error) => {
  console.error(error && error.stack ? error.stack : error);
  process.exit(1);
});

/* end of unfathomably-native-workflow-contract-test.cjs */
