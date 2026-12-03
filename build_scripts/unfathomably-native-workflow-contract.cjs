/*
 * Project: Unfathomably federation smoke tests
 * ------------------------------------------------------------
 *
 * File: unfathomably-native-workflow-contract.cjs
 *
 * Purpose:
 *
 *   Give specialized Playwright lanes one shared definition of a successful
 *   ordinary-user workflow.
 *
 * Responsibilities:
 *
 *   * record named human tasks instead of relying on page-load success
 *   * fail on browser exceptions, console warnings/errors, and HTTP 5xx replies
 *   * record WebSocket transport failures rather than accepting other streams
 *   * require visible, enabled controls for the workflow's primary actions
 *   * prove that a user interacted with the familiar domain instrument
 *   * reject protocol or storage notation exposed as the primary instrument
 *   * emit one machine-readable browser result only after every task passes
 *
 * This file intentionally does NOT contain:
 *
 *   * platform-specific selectors or terminology
 *   * ActivityPub protocol assertions
 *   * stock-peer database assertions
 *   * production browser automation
 */

'use strict';

const MAX_RECORDED_FAILURES = 20;
const CLIENT_ERROR_CONTEXT_WINDOW_MS = 5_000;
const IGNORED_REQUEST_FAILURES = new Set([
  'net::ERR_ABORTED',
  'NS_BINDING_ABORTED',
]);
const INSTRUMENT_STATE_PROPERTY = '__unfathomablyNativeWorkflowInstrument';
const INSTRUMENT_LEDGER_PROPERTY = '__unfathomablyNativeWorkflowInteractionLedger';
const INSTRUMENT_LEDGER_STORAGE_PREFIX = 'unfathomably-native-workflow-interactions:';
const INSTRUMENT_EVENTS = ['change', 'click', 'drop', 'input', 'keydown', 'pointerup'];
const MULTI_CONTROL_INSTRUMENT_PATTERN = /\beditor\b/;
const FILE_EDITOR_INSTRUMENTS = new Set([
  'audio upload editor',
  'model upload editor',
  'photo editor',
  'photo listing editor',
  'route import',
  'video upload editor',
]);
const INSTRUMENT_SHAPE_REQUIREMENTS = new Map([
  ['article editor', { minControls: 5 }],
  ['catalog state and rating', { minControls: 3 }],
  ['chess board', { minButtons: 64 }],
  ['issue lifecycle control', { minControls: 2 }],
  ['player chooser', { minControls: 2 }],
  ['reading progress', { minControls: 2 }],
  ['route import', { minControls: 2 }],
]);
const INSTRUMENT_SURFACE_REQUIREMENTS = new Map([
  ['audio player', { minMedia: 1 }],
  ['live video player', { minMedia: 1 }],
  ['model viewport', { minVisualSurfaces: 1 }],
  ['photo lightbox', { minImages: 1 }],
  ['route map', { minMapSurfaces: 1 }],
  ['video player', { minMedia: 1 }],
]);
const PROTOCOL_FIELD_PATTERN = String.raw`\b(?:activitypub|actor[ _-]?(?:id|uri|url)|ap[ _-]?id|as2|canonical[ _-]?(?:link|uri|url)|(?:collection|game|library|repository)[ _-]?(?:actor[ _-]?)?(?:id|uri)|coordinates?|f3di|fen|(?:from|source|to|destination)[ _-]?square|latitude|longitude|move[ _-]?notation|object[ _-]?(?:id|uri)|pgn|resource[ _-]?url|san|valueflows?)\b`;

/*
 * These outcomes are produced by a native instrument but are not another
 * direct manipulation. For example, stale-turn rejection follows a measured
 * board move and must not invent a second board interaction merely to satisfy
 * the lifecycle contract.
 */
const INSTRUMENTED_OUTCOME_TASKS_BY_PLATFORM = new Map([
  ['castling', new Map([
    ['reject-stale-board-move', 'chess board'],
  ])],
  ['owncast', new Map([
    ['concurrent-reaction', 'live action bar'],
  ])],
  ['pixelfed', new Map([
    ['concurrent-reaction', 'photo action bar'],
  ])],
]);

/*
 * These are user actions performed with each domain's natural instrument.
 * Keep discovery, source links, and protocol-shaped forms out of this list.
 * A new lane must name its defining interaction here before it can claim a
 * passing human workflow.
 */
const DIRECT_TASKS_BY_PLATFORM = new Map([
  ['smithereen', new Map([
    ['create-photo-album', 'album editor'],
    ['edit-photo-album', 'album details editor'],
    ['delete-photo-album', 'album actions menu'],
    ['start-board-topic', 'board topic editor'],
    ['edit-board-topic', 'board topic details editor'],
    ['reply-in-board-topic', 'board discussion'],
    ['delete-board-topic', 'board topic actions menu'],
  ])],
  ['activitypods', new Map([
    ['discuss-project-in-context', 'project discussion'],
    ['create-local-project', 'project workspace editor'],
    ['file-local-project-issue', 'issue editor'],
    ['recover-from-simultaneous-issue-change', 'issue lifecycle control'],
    ['resolve-local-project-issue', 'issue lifecycle control'],
    ['reopen-local-project-issue', 'issue lifecycle control'],
  ])],
  ['bookwyrm', new Map([
    ['add-to-shelf-without-posting', 'reading shelf'],
    ['track-progress-without-posting', 'reading progress'],
    ['publish-deliberate-review', 'review editor'],
  ])],
  ['bonfire-valueflows', new Map([
    ['create-offer-with-plain-language-editor', 'coordination editor'],
    ['save-without-posting', 'coordination tracker'],
    ['respond-to-coordination-item-with-natural-action', 'coordination participant action'],
    ['respond-in-context', 'coordination discussion'],
    ['manage-coordination-lifecycle', 'coordination lifecycle controls'],
    ['delete-coordination-item', 'coordination actions menu'],
  ])],
  ['castling', new Map([
    ['choose-opponent-and-send-challenge', 'player chooser'],
    ['select-legal-move-on-board', 'chess board'],
  ])],
  ['flohmarkt', new Map([
    ['save-without-posting', 'listing watch control'],
    ['message-seller-with-context', 'marketplace conversation'],
    ['publish-photo-listing', 'photo listing editor'],
    ['manage-saved-listing', 'saved listing control'],
  ])],
  ['forgefed', new Map([
    ['create-local-project', 'project workspace editor'],
    ['file-local-project-issue', 'issue editor'],
    ['resolve-local-project-issue', 'issue lifecycle control'],
    ['reopen-local-project-issue', 'issue lifecycle control'],
    ['delete-local-project-issue', 'issue actions menu'],
    ['delete-local-project', 'project actions menu'],
  ])],
  ['funkwhale', new Map([
    ['create-music-library', 'music library editor'],
    ['select-owned-music-library', 'music library chooser'],
    ['publish-audio-with-upload-editor', 'audio upload editor'],
    ['edit-audio-metadata', 'audio metadata editor'],
    ['delete-audio', 'audio actions menu'],
    ['follow-publisher', 'publisher profile controls'],
    ['unfollow-publisher', 'publisher profile controls'],
    ['play-track-in-local-player', 'audio player'],
    ['favourite-through-visible-status', 'track action bar'],
    ['unfavourite-through-visible-status', 'track action bar'],
  ])],
  ['gancio', new Map([
    ['create-event-from-calendar-editor', 'event editor'],
    ['edit-event-from-calendar-editor', 'event editor'],
    ['delete-event', 'event actions menu'],
    ['add-event-to-calendar', 'event calendar'],
    ['like-event', 'event action bar'],
    ['unlike-event', 'event action bar'],
    ['discuss-event', 'event discussion'],
  ])],
  ['ghost', new Map([
    ['publish-long-form-article', 'article editor'],
    ['edit-long-form-article', 'article editor'],
    ['delete-long-form-article', 'article actions menu'],
  ])],
  ['manyfold', new Map([
    ['inspect-model-geometry', 'model viewport'],
    ['track-print-state-without-posting', 'print tracker'],
    ['publish-model-with-upload-editor', 'model upload editor'],
  ])],
  ['mobilizon', new Map([
    ['create-event-from-calendar-editor', 'event editor'],
    ['edit-event-from-calendar-editor', 'event editor'],
    ['delete-event', 'event actions menu'],
    ['add-event-to-calendar', 'event calendar'],
    ['attend-event', 'attendance controls'],
    ['leave-event', 'attendance controls'],
    ['discuss-event', 'event discussion'],
  ])],
  ['mutual-aid', new Map([
    ['create-offer-with-plain-language-editor', 'coordination editor'],
    ['save-without-posting', 'coordination tracker'],
    ['respond-to-coordination-item-with-natural-action', 'coordination participant action'],
    ['respond-in-context', 'coordination discussion'],
    ['manage-coordination-lifecycle', 'coordination lifecycle controls'],
    ['delete-coordination-item', 'coordination actions menu'],
  ])],
  ['neodb', new Map([
    ['add-to-list-without-posting', 'catalog list control'],
    ['rate-and-track-without-posting', 'catalog state and rating'],
    ['publish-deliberate-review', 'catalog review editor'],
    ['remove-from-library', 'catalog library control'],
  ])],
  ['nodebb', new Map([
    ['publish-topic-in-followed-category', 'topic composer'],
    ['reply-in-category-topic', 'topic discussion'],
  ])],
  ['discourse', new Map([
    ['publish-topic-in-followed-category', 'topic composer'],
    ['reply-in-category-topic', 'topic discussion'],
  ])],
  ['owncast', new Map([
    ['play-in-local-player', 'live video player'],
    ['retry-reaction-after-visible-error', 'live action bar'],
    ['react-through-visible-status', 'live action bar'],
    ['unreact-through-visible-status', 'live action bar'],
  ])],
  ['peertube', new Map([
    ['publish-video-with-upload-editor', 'video upload editor'],
    ['edit-video-details', 'video metadata editor'],
    ['recover-stale-video-edit', 'video metadata editor'],
    ['delete-video', 'video actions menu'],
    ['follow-channel', 'channel profile controls'],
    ['leave-channel', 'channel profile controls'],
    ['play-video-in-local-player', 'video player'],
    ['like-through-visible-status', 'video action bar'],
    ['unlike-through-visible-status', 'video action bar'],
    ['dislike-through-visible-status', 'video action bar'],
    ['undislike-through-visible-status', 'video action bar'],
    ['reply-through-visible-status', 'video discussion'],
  ])],
  ['pixelfed', new Map([
    ['follow-photographer', 'photographer profile controls'],
    ['unfollow-photographer', 'photographer profile controls'],
    ['publish-photo', 'photo editor'],
    ['edit-photo-caption', 'photo editor'],
    ['open-photo-lightbox', 'photo lightbox'],
    ['retry-reaction-after-visible-error', 'photo action bar'],
    ['favourite-through-visible-status', 'photo action bar'],
    ['unfavourite-through-visible-status', 'photo action bar'],
    ['reply-through-visible-status', 'photo discussion'],
  ])],
  ['wanderer', new Map([
    ['download-gpx', 'route download'],
    ['inspect-local-map', 'route map'],
    ['track-route-without-posting', 'route tracker'],
    ['import-and-publish-gpx-route', 'route import'],
    ['reject-invalid-route-file-and-retry', 'route import'],
    ['edit-published-route', 'route editor'],
    ['remove-route-from-library', 'route library control'],
  ])],
]);

const cleanField = (value) => String(value)
  .replace(/[\r\n\t]+/g, ' ')
  .replace(/\s+/g, ' ')
  .trim()
  .slice(0, 300);

const resultLine = (name, fields) => {
  const rendered = Object.entries(fields)
    .map(([key, value]) => `${key}=${cleanField(value).replaceAll(' ', '_')}`)
    .join(' ');

  return `${name} ${rendered}`;
};

const locatorDescription = (locator) => {
  try {
    return cleanField(locator.toString());
  } catch (_error) {
    return 'Playwright locator';
  }
};

const createNativeWorkflowAudit = (page, platform) => {
  if (!page || typeof page.on !== 'function' || typeof page.locator !== 'function') {
    throw new TypeError('A Playwright page is required');
  }

  if (!/^[a-z0-9][a-z0-9-]{0,63}$/.test(platform)) {
    throw new TypeError(`Invalid native workflow platform: ${platform}`);
  }

  const failures = [];
  const tasks = new Map();
  const directTasks = new Set();
  const naturalInstruments = new Set();
  const naturalInstrumentLocators = new Map();
  const naturalInstrumentSurfaces = new Set();
  const allowedConsoleErrors = new Map();
  const recentClientResponses = [];
  let directInteractionCount = 0;
  let finished = false;
  let mainFrameNavigations = 0;
  let streamUpdateEvents = 0;
  let webSocketConnections = 0;
  const streamingTransportRequests = new Set();
  const webSocketUrls = new Set();

  const streamProbeSetup = page.addInitScript(() => {
    const BrowserWebSocket = window.WebSocket;
    let openStatusStreams = 0;

    class NativeWorkflowWebSocket extends BrowserWebSocket {
      constructor(...args) {
        super(...args);

        const url = String(args[0] || '');
        const statusStream = /\/api\/v1\/streaming(?:[/?]|$)/.test(url);
        let opened = false;

        if (statusStream) {
          this.addEventListener('open', () => {
            opened = true;
            openStatusStreams += 1;
          }, { once: true });

          this.addEventListener('close', () => {
            if (opened) openStatusStreams = Math.max(0, openStatusStreams - 1);
          }, { once: true });
        }
      }
    }

    Object.defineProperty(window, '__unfathomablyNativeWorkflowOpenStatusStreams', {
      configurable: true,
      get: () => openStatusStreams,
    });
    window.WebSocket = NativeWorkflowWebSocket;
  });

  const recordFailure = (kind, detail) => {
    if (failures.length >= MAX_RECORDED_FAILURES) return;
    failures.push(`${kind}: ${cleanField(detail)}`);
  };

  page.on('pageerror', (error) => {
    recordFailure('page exception', error && error.stack ? error.stack : error);
  });

  page.on('console', (message) => {
    const kind = message.type();
    if (kind !== 'error' && kind !== 'warning') return;

    const text = message.text();
    const remaining = allowedConsoleErrors.get(text) || 0;

    if (kind === 'error' && remaining > 0) {
      allowedConsoleErrors.set(text, remaining - 1);
    } else {
      const cutoff = Date.now() - CLIENT_ERROR_CONTEXT_WINDOW_MS;
      const recentResponse = recentClientResponses.filter(({ at }) => at >= cutoff).at(-1);
      const location = message.location();
      const details = [text];

      if (recentResponse) details.push(recentResponse.detail);
      if (location?.url) details.push(`console source ${location.url}`);

      recordFailure(kind === 'warning' ? 'console warning' : 'console error', details.join('; '));
    }
  });

  page.on('response', (response) => {
    const status = response.status();
    const detail = `${status} ${response.request().method()} ${response.url()}`;

    if (status >= 400 && status < 500) {
      recentClientResponses.push({ at: Date.now(), detail });
      while (recentClientResponses.length > 20) recentClientResponses.shift();
    } else if (status >= 500) {
      recordFailure('HTTP 5xx', detail);
    }
  });

  page.on('requestfailed', (request) => {
    const reason = request.failure()?.errorText || 'unknown failure';
    if (!IGNORED_REQUEST_FAILURES.has(reason)) {
      recordFailure('request failed', `${request.method()} ${request.url()} (${reason})`);
    }
  });

  page.on('request', (request) => {
    if (request.url().includes('/api/v1/streaming')) {
      streamingTransportRequests.add(`${request.method()} ${request.url()}`);
    }
  });

  /*
   * Playwright emits framenavigated for History API transitions as well as
   * document navigation. Native workflows may legitimately close a modal or
   * replace route state after an action. domcontentloaded is the relevant
   * boundary here: it detects a document load or reload without confusing a
   * client-side route update with the fallback behavior this audit forbids.
   */
  page.on('domcontentloaded', () => {
    mainFrameNavigations += 1;
  });

  page.on('websocket', (socket) => {
    webSocketConnections += 1;
    webSocketUrls.add(socket.url());
    socket.on('socketerror', (error) => {
      recordFailure('WebSocket error', `${socket.url()}: ${String(error)}`);
    });
    socket.on('framereceived', (frame) => {
      try {
        const text = typeof frame.payload === 'string'
          ? frame.payload
          : Buffer.from(frame.payload).toString('utf8');
        const envelope = JSON.parse(text);
        if (['update', 'status.update', 'delete'].includes(envelope.event)) {
          streamUpdateEvents += 1;
        }
      } catch (_error) {
        // Other frame types and malformed remote extensions remain the
        // responsibility of the normal streaming parser and error hooks.
      }
    });
  });

  const streamCheckpoint = () => ({
    mainFrameNavigations,
    streamUpdateEvents,
  });

  const requireStreamUpdate = async (checkpoint, description, timeoutMs = 30000) => {
    if (!checkpoint || !Number.isSafeInteger(checkpoint.mainFrameNavigations) ||
        !Number.isSafeInteger(checkpoint.streamUpdateEvents)) {
      throw new TypeError('A native workflow stream checkpoint is required');
    }

    const normalizedDescription = cleanField(description) || 'native workflow update';
    const deadline = Date.now() + timeoutMs;

    while (streamUpdateEvents <= checkpoint.streamUpdateEvents && Date.now() < deadline) {
      await new Promise(resolve => setTimeout(resolve, 100));
    }

    if (streamUpdateEvents <= checkpoint.streamUpdateEvents) {
      throw new Error(`${normalizedDescription} did not arrive over the authenticated status stream`);
    }

    if (mainFrameNavigations !== checkpoint.mainFrameNavigations) {
      throw new Error(`${normalizedDescription} navigated or reloaded the main frame`);
    }

    console.error(resultLine('NATIVE_WORKFLOW_STREAM', {
      platform,
      description: normalizedDescription,
      update_events: streamUpdateEvents - checkpoint.streamUpdateEvents,
      navigation_count: mainFrameNavigations - checkpoint.mainFrameNavigations,
      result: 'passed',
    }));
  };

  const requireAuthenticatedStreamReady = async (timeoutMs = 30000) => {
    if (!Number.isSafeInteger(timeoutMs) || timeoutMs <= 0) {
      throw new TypeError('A positive native workflow stream readiness timeout is required');
    }

    await streamProbeSetup;

    try {
      await page.waitForFunction(
        () => Number(window.__unfathomablyNativeWorkflowOpenStatusStreams || 0) > 0,
        null,
        { timeout: timeoutMs },
      );
    } catch (error) {
      const observedWebSockets = [...webSocketUrls].join(', ') || 'none';
      const observedRequests = [...streamingTransportRequests].join(', ') || 'none';

      throw new Error(
        `Authenticated status stream did not open; WebSockets: ${observedWebSockets}; ` +
        `streaming requests: ${observedRequests}; ${String(error)}`,
      );
    }
  };

  const task = async (name, operation) => {
    const normalizedName = cleanField(name);
    if (!normalizedName) throw new TypeError('A native workflow task needs a name');
    if (tasks.has(normalizedName)) throw new Error(`Native workflow task was repeated: ${normalizedName}`);

    try {
      await operation();
      pass(normalizedName);
    } catch (error) {
      tasks.set(normalizedName, 'failed');
      recordFailure(`task ${normalizedName}`, error && error.stack ? error.stack : error);
      console.error(resultLine('NATIVE_WORKFLOW_TASK', {
        platform,
        task: normalizedName,
        result: 'failed',
      }));
      throw error;
    }
  };

  /*
   * Some legacy drivers already have carefully bounded sequential operations.
   * Let them mark a task only after their existing assertions complete, while
   * new drivers can use task() to keep operation and result recording together.
   */
  const pass = (name) => {
    const normalizedName = cleanField(name);
    if (!normalizedName) throw new TypeError('A native workflow task needs a name');
    if (tasks.has(normalizedName)) throw new Error(`Native workflow task was repeated: ${normalizedName}`);

    const outcomeInstrument = INSTRUMENTED_OUTCOME_TASKS_BY_PLATFORM
      .get(platform)
      ?.get(normalizedName);
    if (outcomeInstrument && !naturalInstruments.has(outcomeInstrument)) {
      throw new Error(`Instrumented outcome ${normalizedName} did not expose its ${outcomeInstrument}`);
    }

    tasks.set(normalizedName, 'passed');
    // Browser drivers reserve stdout for their JSON result. Keep workflow
    // evidence machine-readable on stderr so command substitution remains
    // backward compatible with the existing shell adapters.
    console.error(resultLine('NATIVE_WORKFLOW_TASK', {
      platform,
      task: normalizedName,
      result: 'passed',
    }));
  };

  /*
   * A direct task is the action that makes this a native workflow rather than
   * a catalog page. Examples include moving a piece on a board, choosing a
   * shelf, playing media, selecting attendance, or uploading the actual file.
   * Discovery and opening an external source must remain ordinary pass tasks.
   */
  const directPass = async (name) => {
    const normalizedName = cleanField(name);
    const permittedTasks = DIRECT_TASKS_BY_PLATFORM.get(platform);
    const requiredInstrument = permittedTasks?.get(normalizedName);
    if (!requiredInstrument) {
      throw new Error(`Unrecognized direct-manipulation task for ${platform}: ${normalizedName}`);
    }
    if (!naturalInstruments.has(requiredInstrument)) {
      throw new Error(`Direct task ${normalizedName} did not expose its ${requiredInstrument}`);
    }
    if (INSTRUMENT_SURFACE_REQUIREMENTS.has(requiredInstrument)
      && !naturalInstrumentSurfaces.has(requiredInstrument)) {
      throw new Error(`Direct task ${normalizedName} did not expose the working surface for its ${requiredInstrument}`);
    }

    const interactions = await page.evaluate((options) => {
      const ledger = window[options.ledgerProperty];
      const inMemoryValue = ledger?.[options.instrumentName];
      const storedValue = Number.parseInt(
        window.sessionStorage.getItem(options.storageKey) || '0',
        10,
      );

      return Math.max(
        Number.isSafeInteger(inMemoryValue) ? inMemoryValue : 0,
        Number.isSafeInteger(storedValue) ? storedValue : 0,
      );
    }, {
      instrumentName: requiredInstrument,
      ledgerProperty: INSTRUMENT_LEDGER_PROPERTY,
      operation: 'read-interactions',
      storageKey: `${INSTRUMENT_LEDGER_STORAGE_PREFIX}${requiredInstrument}`,
    });

    if (interactions < 1) {
      throw new Error(`Direct task ${normalizedName} recorded no user interaction inside its ${requiredInstrument}`);
    }

    await page.evaluate((options) => {
      const ledger = window[options.ledgerProperty];
      if (ledger) ledger[options.instrumentName] = 0;
      window.sessionStorage.setItem(options.storageKey, '0');
    }, {
      instrumentName: requiredInstrument,
      ledgerProperty: INSTRUMENT_LEDGER_PROPERTY,
      operation: 'reset-interactions',
      storageKey: `${INSTRUMENT_LEDGER_STORAGE_PREFIX}${requiredInstrument}`,
    });

    directInteractionCount += interactions;
    pass(normalizedName);
    directTasks.add(normalizedName);
    console.error(resultLine('NATIVE_WORKFLOW_DIRECT_MANIPULATION', {
      platform,
      task: normalizedName,
      interactions,
      result: 'passed',
    }));
  };

  const requireVisibleControl = async (name, locator) => {
    await locator.waitFor({ state: 'visible', timeout: 60000 });

    const count = await locator.count();
    if (count !== 1) {
      throw new Error(`${name} must identify one control, found ${count}: ${locatorDescription(locator)}`);
    }

    const enabledDeadline = Date.now() + 5000;

    while (!await locator.isEnabled() && Date.now() < enabledDeadline) {
      await page.waitForTimeout(50);
    }

    if (!await locator.isEnabled()) {
      throw new Error(`${name} is not enabled: ${locatorDescription(locator)}`);
    }
  };

  const requireNaturalInstrument = async (name, locator) => {
    const normalizedName = cleanField(name);
    const permittedTasks = DIRECT_TASKS_BY_PLATFORM.get(platform);
    const permittedInstruments = new Set(permittedTasks ? permittedTasks.values() : []);
    if (!permittedInstruments.has(normalizedName)) {
      throw new Error(`Unrecognized natural instrument for ${platform}: ${normalizedName}`);
    }

    const count = await locator.count();
    if (count !== 1) {
      throw new Error(`${normalizedName} must identify one instrument, found ${count}: ${locatorDescription(locator)}`);
    }
    if (!await locator.isVisible()) {
      throw new Error(`${normalizedName} is not visible: ${locatorDescription(locator)}`);
    }

    const instrumentShape = await locator.evaluateAll((elements, _options) => {
      const buttons = new Set();
      const controls = new Set();
      const fileInputs = new Set();
      const images = new Set();
      const mapSurfaces = new Set();
      const media = new Set();
      const visualSurfaces = new Set();

      for (const root of elements) {
        const candidates = [];
        if (root.matches?.('button, input, select, textarea, [contenteditable="true"]')) candidates.push(root);
        candidates.push(...root.querySelectorAll?.('button, input, select, textarea, [contenteditable="true"]') || []);

        const collect = (target, selector) => {
          if (root.matches?.(selector)) target.add(root);
          for (const element of root.querySelectorAll?.(selector) || []) target.add(element);
        };

        collect(buttons, 'button');
        collect(images, 'canvas, img, picture, video');
        collect(mapSurfaces, '.leaflet-container, [data-testid*="map"], [role="application"]');
        collect(media, 'audio, video');
        collect(
          visualSurfaces,
          'canvas, svg, img, [data-testid*="model"], [role="application"], [role="img"]',
        );

        for (const control of candidates) {
          if (control.matches?.('input[type="file"]')) fileInputs.add(control);
          if (control.matches?.('input[type="hidden"]')) continue;
          const style = window.getComputedStyle(control);
          if (style.visibility === 'hidden' || style.display === 'none' || control.getClientRects().length === 0) continue;
          controls.add(control);
        }
      }

      return {
        buttonCount: buttons.size,
        controlCount: controls.size,
        fileInputCount: fileInputs.size,
        imageCount: images.size,
        mapSurfaceCount: mapSurfaces.size,
        mediaCount: media.size,
        visualSurfaceCount: visualSurfaces.size,
      };
    }, { operation: 'inspect-instrument-shape' });

    const shapeRequirement = INSTRUMENT_SHAPE_REQUIREMENTS.get(normalizedName) || {};

    if (instrumentShape.buttonCount < (shapeRequirement.minButtons || 0)) {
      throw new Error(`${normalizedName} does not expose its required direct-manipulation buttons`);
    }

    if (instrumentShape.controlCount < (shapeRequirement.minControls || 0)) {
      throw new Error(`${normalizedName} does not expose its complete set of controls`);
    }

    if (MULTI_CONTROL_INSTRUMENT_PATTERN.test(normalizedName) && instrumentShape.controlCount < 2) {
      throw new Error(`${normalizedName} must expose a complete multi-control editor`);
    }

    if (FILE_EDITOR_INSTRUMENTS.has(normalizedName) && instrumentShape.fileInputCount < 1) {
      throw new Error(`${normalizedName} must contain its file chooser`);
    }

    const scanProtocolFields = (rootLocator) => rootLocator.evaluateAll((elements, options) => {
      const pattern = new RegExp(options.protocolFieldPattern, 'i');
      const descriptions = [];

      for (const root of elements) {
        const fields = [];
        if (root.matches?.('input, textarea, select, [contenteditable="true"]')) fields.push(root);
        fields.push(...root.querySelectorAll?.('input, textarea, select, [contenteditable="true"]') || []);

        for (const field of fields) {
          if (field instanceof HTMLInputElement && field.type === 'hidden') continue;
          const style = window.getComputedStyle(field);
          if (style.visibility === 'hidden' || style.display === 'none' || field.getClientRects().length === 0) continue;

          /*
           * Protocol diagnostics may be useful to advanced users, but they
           * must not become the ordinary task. A read-only value inside a
           * details disclosure is documentation, not a required form field.
           */
          const advancedDisclosure = field.closest?.('details');
          const readOnly = field.matches?.('[readonly], [disabled]') ||
            field.getAttribute('aria-readonly') === 'true';
          if (advancedDisclosure && readOnly) continue;

          const labels = Array.from(field.labels || [], label => label.textContent || '');
          const semanticDescription = [
            field.getAttribute('aria-label'),
            field.getAttribute('id'),
            field.getAttribute('name'),
            ...labels,
          ].filter(Boolean).join(' ');
          const placeholder = field.getAttribute('placeholder') || '';
          const description = [semanticDescription, placeholder].filter(Boolean).join(' ');
          const isTopicField = /\b(?:categories|category|tags?|topics?)\b/i.test(semanticDescription);

          if (pattern.test(semanticDescription) || (!isTopicField && pattern.test(placeholder))) {
            descriptions.push(description.slice(0, 160));
          }
        }
      }

      return [...new Set(descriptions)];
    }, {
      operation: 'scan-protocol-fields',
      protocolFieldPattern: PROTOCOL_FIELD_PATTERN,
    });

    /*
     * Some workflows identify a button or media element as their instrument.
     * Scan both that locator and the visible page so a narrow locator cannot
     * hide raw protocol fields elsewhere in the primary task form.
     */
    const protocolFields = [...new Set([
      ...await scanProtocolFields(locator),
      ...await scanProtocolFields(page.locator('body')),
    ])];

    if (protocolFields.length > 0) {
      throw new Error(`${normalizedName} exposes protocol or storage fields as primary controls: ${protocolFields.join('; ')}`);
    }

    await locator.evaluateAll((elements, options) => {
      const ledger = window[options.ledgerProperty] || Object.create(null);
      ledger[options.instrumentName] = 0;
      window[options.ledgerProperty] = ledger;
      window.sessionStorage.setItem(options.storageKey, '0');

      for (const element of elements) {
        const previous = element[options.stateProperty];
        if (previous?.cleanup) previous.cleanup();

        const state = { interactions: 0 };
        const recordInteraction = () => {
          state.interactions += 1;
          ledger[options.instrumentName] += 1;

          const storedValue = Number.parseInt(
            window.sessionStorage.getItem(options.storageKey) || '0',
            10,
          );

          window.sessionStorage.setItem(
            options.storageKey,
            String(Number.isSafeInteger(storedValue) ? storedValue + 1 : 1),
          );
        };
        for (const eventName of options.events) {
          element.addEventListener(eventName, recordInteraction, true);
        }
        state.cleanup = () => {
          for (const eventName of options.events) {
            element.removeEventListener(eventName, recordInteraction, true);
          }
        };
        element[options.stateProperty] = state;
      }
    }, {
      events: INSTRUMENT_EVENTS,
      instrumentName: normalizedName,
      ledgerProperty: INSTRUMENT_LEDGER_PROPERTY,
      operation: 'install-interaction-probe',
      stateProperty: INSTRUMENT_STATE_PROPERTY,
      storageKey: `${INSTRUMENT_LEDGER_STORAGE_PREFIX}${normalizedName}`,
    });

    naturalInstruments.add(normalizedName);
    naturalInstrumentLocators.set(normalizedName, locator);

    const surfaceRequirement = INSTRUMENT_SURFACE_REQUIREMENTS.get(normalizedName);
    if (surfaceRequirement
      && instrumentShape.imageCount >= (surfaceRequirement.minImages || 0)
      && instrumentShape.mapSurfaceCount >= (surfaceRequirement.minMapSurfaces || 0)
      && instrumentShape.mediaCount >= (surfaceRequirement.minMedia || 0)
      && instrumentShape.visualSurfaceCount >= (surfaceRequirement.minVisualSurfaces || 0)) {
      naturalInstrumentSurfaces.add(normalizedName);
    }

    console.error(resultLine('NATIVE_WORKFLOW_NATURAL_INSTRUMENT', {
      platform,
      instrument: normalizedName,
      result: 'passed',
    }));
  };

  const confirmNaturalInstrumentSurface = async (name, locator) => {
    const normalizedName = cleanField(name);
    const requirement = INSTRUMENT_SURFACE_REQUIREMENTS.get(normalizedName);
    if (!requirement || !naturalInstruments.has(normalizedName)) {
      throw new Error(`Cannot confirm an unregistered instrument surface: ${normalizedName}`);
    }

    const count = await locator.count();
    if (count !== 1 || !await locator.isVisible()) {
      throw new Error(`${normalizedName} did not expose one visible working surface`);
    }

    const shape = await locator.evaluateAll((elements) => {
      const collect = (selector) => {
        const matches = new Set();
        for (const root of elements) {
          if (root.matches?.(selector)) matches.add(root);
          for (const element of root.querySelectorAll?.(selector) || []) matches.add(element);
        }
        return matches.size;
      };

      return {
        imageCount: collect('canvas, img, picture, video'),
        mapSurfaceCount: collect('.leaflet-container, [data-testid*="map"], [role="application"]'),
        mediaCount: collect('audio, video'),
        visualSurfaceCount: collect('canvas, svg, img, [data-testid*="model"], [role="application"], [role="img"]'),
      };
    }, { operation: 'confirm-instrument-surface' });

    if (shape.imageCount < (requirement.minImages || 0)
      || shape.mapSurfaceCount < (requirement.minMapSurfaces || 0)
      || shape.mediaCount < (requirement.minMedia || 0)
      || shape.visualSurfaceCount < (requirement.minVisualSurfaces || 0)) {
      throw new Error(`${normalizedName} did not expose its required working surface`);
    }

    naturalInstrumentSurfaces.add(normalizedName);
    console.error(resultLine('NATIVE_WORKFLOW_INSTRUMENT_SURFACE', {
      instrument: normalizedName,
      platform,
      result: 'passed',
    }));
  };

  const requireAbsentPrimaryField = async (name, locator) => {
    const visible = await locator.evaluateAll((elements) => elements.some((element) => {
      const style = window.getComputedStyle(element);
      return style.visibility !== 'hidden' && style.display !== 'none';
    }));

    if (visible) {
      throw new Error(`${name} is exposed as a primary field: ${locatorDescription(locator)}`);
    }
  };

  /*
   * Some adverse-path browser tests intentionally provoke an HTTP error and
   * then prove that the UI recovers from it. Chromium also emits a generic
   * console error for that response. Drivers may permit one exact message so
   * the expected browser diagnostic does not hide any second or different
   * console failure.
   */
  const allowConsoleErrorOnce = (message) => {
    const normalizedMessage = cleanField(message);
    if (!normalizedMessage) throw new TypeError('An expected console error needs an exact message');
    allowedConsoleErrors.set(normalizedMessage, (allowedConsoleErrors.get(normalizedMessage) || 0) + 1);
  };

  const finish = (requiredTasks) => {
    if (finished) throw new Error('Native workflow audit was finished more than once');
    finished = true;

    const normalizedRequiredTasks = requiredTasks.map(cleanField);
    const missing = normalizedRequiredTasks.filter((name) => tasks.get(name) !== 'passed');
    if (missing.length > 0) recordFailure('missing tasks', missing.join(', '));
    const requiredTaskNames = new Set(normalizedRequiredTasks);
    const requiredDirectTasks = [...directTasks].filter((name) => requiredTaskNames.has(name));
    if (requiredDirectTasks.length === 0) {
      recordFailure('missing direct manipulation', 'discovery or protocol-form work is not a native human workflow');
    }

    const platformDirectTasks = DIRECT_TASKS_BY_PLATFORM.get(platform) || new Map();
    const directTasksClaimedByFinish = normalizedRequiredTasks.filter((name) => platformDirectTasks.has(name));
    const directTasksWithoutEvidence = directTasksClaimedByFinish.filter((name) => !directTasks.has(name));
    if (directTasksWithoutEvidence.length > 0) {
      recordFailure(
        'missing direct-manipulation evidence',
        directTasksWithoutEvidence.join(', '),
      );
    }

    const undeclaredDirectTasks = [...directTasks].filter((name) => !requiredTaskNames.has(name));
    if (undeclaredDirectTasks.length > 0) {
      recordFailure('direct manipulation omitted from required tasks', undeclaredDirectTasks.join(', '));
    }

    if (failures.length > 0) {
      for (const failure of failures) console.error(`NATIVE_WORKFLOW_FAILURE ${cleanField(failure)}`);
      throw new Error(
        `Native workflow browser audit failed with ${failures.length} recorded problem(s): ${failures.join('; ')}`,
      );
    }

    console.error(resultLine('BROWSER_WORKFLOW_RESULT', {
      platform,
      human_workflow: 'passed',
      tasks: normalizedRequiredTasks.length,
      direct_actions: directTasks.size,
      instrument_interactions: directInteractionCount,
      natural_instruments: naturalInstruments.size,
      websocket_connections: webSocketConnections,
      stream_update_events: streamUpdateEvents,
      browser_errors: 0,
      backend_5xx: 0,
      browser_warnings: 0,
      websocket_errors: 0,
    }));
  };

  return {
    allowConsoleErrorOnce,
    confirmNaturalInstrumentSurface,
    directPass,
    finish,
    pass,
    requireAbsentPrimaryField,
    requireAuthenticatedStreamReady,
    requireNaturalInstrument,
    requireStreamUpdate,
    requireVisibleControl,
    streamCheckpoint,
    task,
  };
};

module.exports = {
  createNativeWorkflowAudit,
};

/* end of unfathomably-native-workflow-contract.cjs */
