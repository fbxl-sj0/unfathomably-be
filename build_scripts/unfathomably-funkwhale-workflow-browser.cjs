/*
 * Project: Unfathomably federation compatibility harness
 * ------------------------------------------------------
 *
 * File: unfathomably-funkwhale-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Prove that Funkwhale federation is usable as a music workflow through
 *   ordinary Unfathomably controls.
 *
 * Responsibilities:
 *
 *   - follow and unfollow a Funkwhale publisher from its local profile
 *   - find a received track by title
 *   - play real audio through the route-persistent player
 *   - create and select a named local music library
 *   - publish local audio through the file-first Worlds editor
 *   - revise an authored track through the visible audio metadata editor
 *   - prove visible edit failure, retry, and concurrent-tab convergence
 *   - delete authored audio through the visible status actions menu
 *   - require meaningful playback to create one federated Listen
 *   - favourite and unfavourite through visible status controls
 *
 * This file intentionally does NOT contain:
 *
 *   - direct mutation calls that bypass the frontend
 *   - Funkwhale database assertions
 *   - production browser automation
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.FUNKWHALE_TOKEN;
const action = process.env.FUNKWHALE_ACTION;
const publisherAcct = process.env.FUNKWHALE_PUBLISHER_ACCT;
const trackTitle = process.env.FUNKWHALE_TRACK_TITLE;
const statusId = process.env.FUNKWHALE_STATUS_ID;
const statusAcct = process.env.FUNKWHALE_STATUS_ACCT;
const uploadFile = process.env.FUNKWHALE_UPLOAD_FILE;
const libraryName = process.env.FUNKWHALE_LIBRARY_NAME;
const editedTrackTitle = process.env.FUNKWHALE_EDITED_TRACK_TITLE;
const editedArtist = process.env.FUNKWHALE_EDITED_ARTIST;
const editedAlbum = process.env.FUNKWHALE_EDITED_ALBUM;
const proveAdverseEdit = process.env.FUNKWHALE_PROVE_ADVERSE_EDIT === '1';
const proveConcurrentEdit = process.env.FUNKWHALE_PROVE_CONCURRENT_EDIT === '1';

async function responseJson(response) {
  const text = await response.text();

  try {
    return JSON.parse(text);
  } catch (_error) {
    throw new Error(`Expected JSON from ${response.url()}, received ${text.slice(0, 300)}`);
  }
}

function requireEnvironment() {
  const actions = ['create-library', 'delete', 'edit', 'follow', 'play-like', 'publish', 'unlike', 'unfollow'];
  if (!site || !token || !actions.includes(action)) {
    throw new Error('Funkwhale browser workflow environment is incomplete');
  }

  if (['follow', 'unfollow'].includes(action) && !publisherAcct) {
    throw new Error(`Funkwhale ${action} workflow requires a publisher account`);
  }

  if (['play-like', 'unlike'].includes(action) && (!trackTitle || !statusId || !statusAcct)) {
    throw new Error(`Funkwhale ${action} workflow requires a local track identity`);
  }

  if (action === 'publish' && (!trackTitle || !uploadFile)) {
    throw new Error('Funkwhale publishing workflow requires an audio title and mounted media file');
  }

  if (action === 'edit' && (
    !trackTitle || !statusId || !statusAcct || !editedTrackTitle || !editedArtist || !editedAlbum
  )) {
    throw new Error('Funkwhale editing workflow requires the authored track and revised music metadata');
  }

  if (action === 'delete' && (!trackTitle || !statusId || !statusAcct)) {
    throw new Error('Funkwhale deletion workflow requires the authored track identity');
  }

  if (action === 'create-library' && !libraryName) {
    throw new Error('Funkwhale library creation requires a recognizable library name');
  }
}

async function openPublisher(page) {
  await page.goto(`${site}/@${publisherAcct}`, { waitUntil: 'domcontentloaded', timeout: 60000 });
  await page.locator('body').waitFor({ state: 'visible', timeout: 30000 });
}

async function followPublisher(page, audit) {
  await openPublisher(page);
  const follow = page.getByRole('button', { name: /^Follow$/ }).first();
  await audit.requireVisibleControl('Follow Funkwhale publisher', follow);
  await audit.requireNaturalInstrument('publisher profile controls', follow);

  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && /\/api\/v1\/accounts\/[^/]+\/follow$/.test(new URL(response.url()).pathname)
  ), { timeout: 30000 });

  await follow.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Following the Funkwhale publisher returned HTTP ${response.status()}`);

  const relationship = await responseJson(response);
  if (!relationship.following && !relationship.requested) {
    throw new Error('Following the Funkwhale publisher did not create a relationship or request');
  }

  audit.pass('find-publisher');
  await audit.directPass('follow-publisher');
  audit.finish(['find-publisher', 'follow-publisher']);

  return { relationship };
}

async function unfollowPublisher(page, audit) {
  await openPublisher(page);
  const unfollow = page.getByRole('button', { name: /^Unfollow$/ }).first();
  await audit.requireVisibleControl('Unfollow Funkwhale publisher', unfollow);
  await audit.requireNaturalInstrument('publisher profile controls', unfollow);

  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && /\/api\/v1\/accounts\/[^/]+\/unfollow$/.test(new URL(response.url()).pathname)
  ), { timeout: 30000 });

  await unfollow.click();

  /*
   * Current Unfathomably FE submits an unfollow directly. Older Soapbox-style
   * interfaces can display a confirmation dialog first, so the compatibility
   * workflow must recognize both interactions while still proving the API call.
   */
  const confirm = page.getByRole('dialog').getByRole('button', { name: /^Unfollow$/ }).last();
  const outcome = await Promise.race([
    responsePromise.then((response) => ({ kind: 'response', response })),
    confirm.waitFor({ state: 'visible', timeout: 10000 }).then(() => ({ kind: 'confirm' })),
  ]);

  let response;

  if (outcome.kind === 'confirm') {
    await audit.requireVisibleControl('Confirm unfollowing Funkwhale publisher', confirm);
    await confirm.click();
    response = await responsePromise;
  } else {
    response = outcome.response;
  }

  if (!response.ok()) throw new Error(`Unfollowing the Funkwhale publisher returned HTTP ${response.status()}`);

  const relationship = await responseJson(response);
  if (relationship.following || relationship.requested) {
    throw new Error('Unfollowing the Funkwhale publisher left an active relationship or request');
  }

  await audit.directPass('unfollow-publisher');
  audit.finish(['unfollow-publisher']);

  return { relationship };
}

async function openTrackStatus(page) {
  await page.goto(`${site}/@${statusAcct}/posts/${statusId}`, {
    waitUntil: 'domcontentloaded',
    timeout: 60000,
  });
  await page.getByText(trackTitle, { exact: false }).first().waitFor({ timeout: 30000 });
}

async function playAndLike(page, audit) {
  await page.goto(`${site}/worlds/audio`, { waitUntil: 'domcontentloaded', timeout: 60000 });

  const title = page.getByText(trackTitle, { exact: false }).first();
  const trackVisible = await title.waitFor({ timeout: 10000 })
    .then(() => true)
    .catch(() => false);

  if (!trackVisible) {
    const search = page.getByLabel('Search received audio', { exact: true });
    const submit = page.getByRole('button', { name: /^Search received audio$/ });
    await audit.requireVisibleControl('Search received audio', search);
    await audit.requireVisibleControl('Submit received audio search', submit);
    await search.fill(trackTitle);
    await submit.click();
  }

  await title.waitFor({ timeout: 30000 });
  const audioWasPlaying = await page.locator('audio').evaluateAll((elements) => elements.some((element) => (
    element instanceof HTMLAudioElement && (!element.paused || element.currentTime > 0)
  )));
  if (audioWasPlaying) {
    throw new Error('Funkwhale audio played before the user selected Play');
  }

  const trackCard = title.locator('xpath=ancestor::*[.//button[@aria-label="Play docked"]][1]');
  const play = trackCard.getByRole('button', { name: /^Play docked$/ }).first();
  await audit.requireVisibleControl('Play Funkwhale track', play);
  await audit.requireNaturalInstrument('audio player', play);

  await play.click();
  const audio = page.getByTestId('floating-media-player').locator('audio').first();
  await audio.waitFor({ state: 'attached', timeout: 30000 });
  await audit.confirmNaturalInstrumentSurface('audio player', audio);
  await page.waitForFunction(() => {
    const element = document.querySelector('[data-testid="floating-media-player"] audio');
    return element instanceof HTMLAudioElement && !element.paused && element.currentTime > 0;
  }, undefined, { timeout: 30000 });

  const isPlaying = await audio.evaluate((element) => (
    element instanceof HTMLAudioElement && !element.paused && element.currentTime > 0
  ));
  if (!isPlaying) throw new Error('Funkwhale track did not play in the local audio player');

  audit.pass('discover-track-by-title');
  await audit.directPass('play-track-in-local-player');

  await openTrackStatus(page);
  const recordListen = page.getByRole('button', { name: /^Record listen$/ }).first();
  await audit.requireVisibleControl('Record Funkwhale listen', recordListen);
  const listenResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    new URL(response.url()).pathname === `/api/v1/statuses/${statusId}/listen`
  ), { timeout: 30000 });

  await recordListen.click();
  const listenResponse = await listenResponsePromise;
  if (!listenResponse.ok()) throw new Error(`Recording the Funkwhale Listen returned HTTP ${listenResponse.status()}`);
  audit.pass('record-listen-after-playback');

  const like = page.getByRole('button', { name: /^Like$/ }).first();
  await audit.requireVisibleControl('Favourite Funkwhale track', like);
  await audit.requireNaturalInstrument('track action bar', like);
  const likeResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    new URL(response.url()).pathname === `/api/v1/statuses/${statusId}/favourite`
  ), { timeout: 30000 });

  await like.click();
  const likeResponse = await likeResponsePromise;
  if (!likeResponse.ok()) throw new Error(`Favouriting the Funkwhale track returned HTTP ${likeResponse.status()}`);

  const status = await responseJson(likeResponse);
  if (status.favourited !== true) throw new Error('Funkwhale track did not become favourited');

  await audit.directPass('favourite-through-visible-status');
  audit.finish([
    'discover-track-by-title',
    'play-track-in-local-player',
    'record-listen-after-playback',
    'favourite-through-visible-status',
  ]);

  return { listenStatus: listenResponse.status(), status };
}

async function unlikeTrack(page, audit) {
  await openTrackStatus(page);
  const unlike = page.getByRole('button', { name: /^(Unlike|Remove like)$/ }).first();
  await audit.requireVisibleControl('Unfavourite Funkwhale track', unlike);
  await audit.requireNaturalInstrument('track action bar', unlike);
  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    new URL(response.url()).pathname === `/api/v1/statuses/${statusId}/unfavourite`
  ), { timeout: 30000 });

  await unlike.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Unfavouriting the Funkwhale track returned HTTP ${response.status()}`);

  const status = await responseJson(response);
  if (status.favourited !== false) throw new Error('Funkwhale track remained favourited');

  await audit.directPass('unfavourite-through-visible-status');
  audit.finish(['unfavourite-through-visible-status']);

  return { status };
}

async function createLocalLibrary(page, audit) {
  await page.goto(`${site}/worlds/audio?view=create`, { waitUntil: 'domcontentloaded', timeout: 60000 });

  const reveal = page.getByRole('button', { name: /^Create a music library$/ });
  await audit.requireVisibleControl('Create a music library', reveal);
  await reveal.click();

  const name = page.getByLabel('Library name', { exact: true });
  const description = page.getByLabel('What belongs in this library?', { exact: true });
  const editor = name.locator('xpath=ancestor::section[1]');
  await audit.requireNaturalInstrument('music library editor', editor);
  await name.fill(libraryName);
  await description.fill('A browser-created collection used to prove native Funkwhale publication.');

  const create = page.getByRole('button', { name: /^Create library$/ });
  await audit.requireVisibleControl('Confirm music library creation', create);
  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    new URL(response.url()).pathname === '/api/v1/audio_libraries'
  ), { timeout: 60000 });
  await create.click();
  const response = await responsePromise;
  if (response.status() !== 201) throw new Error(`Creating the music library returned HTTP ${response.status()}`);

  const library = await responseJson(response);
  if (!library.id || !library.actor_url || library.name !== libraryName) {
    throw new Error('Created music library omitted its local identity or recognizable name');
  }

  await audit.directPass('create-music-library');
  audit.finish(['create-music-library']);

  return {
    localLibraryActor: library.actor_url,
    localLibraryId: String(library.id),
    localLibraryName: library.name,
  };
}

async function publishLocalAudio(page, audit) {
  await page.goto(`${site}/worlds/audio?view=create`, { waitUntil: 'domcontentloaded', timeout: 60000 });

  const library = page.getByLabel('Music library', { exact: true });
  await audit.requireVisibleControl('Music library', library);
  await library.locator('option').nth(1).waitFor({ state: 'attached', timeout: 30000 });
  await audit.requireNaturalInstrument('music library chooser', library);
  await library.selectOption({ index: 1 });
  await audit.directPass('select-owned-music-library');

  const fileInput = page.locator('input[type="file"][accept*="audio/"]').first();
  await fileInput.waitFor({ state: 'attached', timeout: 30000 });
  const editor = fileInput.locator('xpath=ancestor::form[1]');
  await audit.requireVisibleControl('Audio file', fileInput);

  const uploadResponsePromise = page.waitForResponse((response) => {
    const path = new URL(response.url()).pathname;
    return response.request().method() === 'POST' && ['/api/v1/media', '/api/v2/media'].includes(path);
  }, { timeout: 60000 });
  await fileInput.setInputFiles(uploadFile);
  const uploadResponse = await uploadResponsePromise;
  if (!uploadResponse.ok()) {
    const responseBody = (await uploadResponse.text().catch(() => '')).slice(0, 1000);
    const detail = responseBody ? `: ${responseBody}` : '';
    throw new Error(`Uploading the local audio returned HTTP ${uploadResponse.status()}${detail}`);
  }

  const titleInput = page.getByPlaceholder('The title listeners will recognize');
  const description = page.getByPlaceholder('Introduce the recording, credits, context, and anything listeners should know.');
  const artist = page.getByPlaceholder('The performer, creator, or podcast');
  const album = page.getByPlaceholder('Optional album, release, or podcast series');
  await audit.requireNaturalInstrument('audio upload editor', editor);
  await audit.requireVisibleControl('Audio title', titleInput);
  await audit.requireVisibleControl('Audio description', description);
  await audit.requireVisibleControl('Audio artist', artist);
  await audit.requireVisibleControl('Audio album', album);
  await titleInput.fill(trackTitle);
  await description.fill('A browser-uploaded recording used to prove the ordinary Unfathomably authoring workflow.');
  await artist.fill('Unfathomably smoke artist');
  await album.fill('Unfathomably smoke album');

  const publish = page.getByRole('button', { name: /^Publish audio$/ });
  await audit.requireVisibleControl('Publish audio', publish);
  const createResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    new URL(response.url()).pathname === '/api/v1/discovery/native-objects'
  ), { timeout: 60000 });
  const streamCheckpoint = audit.streamCheckpoint();
  await publish.click();
  const createResponse = await createResponsePromise;
  if (!createResponse.ok()) throw new Error(`Publishing the local audio returned HTTP ${createResponse.status()}`);

  const status = await responseJson(createResponse);
  if (!status.id || !status.uri || !Array.isArray(status.media_attachments) || status.media_attachments.length === 0) {
    throw new Error('Published audio response omitted its status identity or uploaded media');
  }

  await page.getByText('Published successfully. Its native actions are available on the item.', { exact: true })
    .waitFor({ timeout: 30000 });
  await audit.requireStreamUpdate(streamCheckpoint, 'published audio');
  await audit.directPass('publish-audio-with-upload-editor');
  audit.finish(['select-owned-music-library', 'publish-audio-with-upload-editor']);

  return {
    localAudioId: String(status.id),
    localAudioUri: status.uri,
  };
}

async function openAudioEditor(page, audit, { navigate = true, review = false } = {}) {
  if (navigate) {
    await openTrackStatus(page);
    await page.getByText(trackTitle, { exact: false }).first().waitFor({ timeout: 30000 });
  }

  const reveal = page.getByRole('button', { name: /^Edit audio details$/ });
  await audit.requireVisibleControl('Edit audio details', reveal);
  await reveal.click();

  const title = page.getByLabel('Track title', { exact: true });
  const artist = page.getByLabel('Artist', { exact: true });
  const album = page.getByLabel('Album or series', { exact: true });
  const editor = title.locator('xpath=ancestor::form[1]');
  await audit.requireNaturalInstrument('audio metadata editor', editor);
  await audit.requireVisibleControl('Track title', title);
  await audit.requireVisibleControl('Artist', artist);
  await audit.requireVisibleControl('Album or series', album);
  if (review && (
    await title.inputValue() !== editedTrackTitle
    || await artist.inputValue() !== editedArtist
    || await album.inputValue() !== editedAlbum
  )) {
    throw new Error('Reopening the conflicting editor did not show the streamed current track');
  }
  await title.fill(editedTrackTitle);
  await artist.fill(editedArtist);
  await album.fill(editedAlbum);

  const save = page.getByRole('button', { name: /^Save audio details$/ });
  await audit.requireVisibleControl('Save audio details', save);

  return { album, artist, editor, save, title };
}

// Optimistic revision protection permits one winner, not two stale overwrites.
// An unexpected error must still fail; only the deliberately raced 409 is valid.
function classifyAudioEditResponses(statuses, concurrent) {
  const accepted = [];
  const conflicts = [];
  statuses.forEach((status, index) => {
    if (status >= 200 && status < 300) accepted.push(index);
    else if (status === 409) conflicts.push(index);
  });
  const valid = concurrent
    ? statuses.length === 2 && accepted.length === 1 && conflicts.length === 1
    : statuses.length === 1 && accepted.length === 1;
  if (!valid) throw new Error(`Unexpected audio edit responses: ${JSON.stringify(statuses)}`);
  return { accepted, conflicts };
}

async function editLocalAudio(context, page, audit, statusCountBefore) {
  const firstEditor = await openAudioEditor(page, audit);
  let expectedError = null;

  if (proveAdverseEdit) {
    expectedError = 'This track changed elsewhere. Review it and try again.';
    const routePattern = `**/api/v1/discovery/native-objects/${statusId}`;
    const rejectStaleEdit = route => route.fulfill({
      body: JSON.stringify({ error: expectedError }),
      contentType: 'application/json',
      status: 409,
    });
    await page.route(routePattern, rejectStaleEdit);
    const rejectedResponsePromise = page.waitForResponse((response) => (
      response.request().method() === 'PUT'
      && response.status() === 409
      && new URL(response.url()).pathname === `/api/v1/discovery/native-objects/${statusId}`
    ), { timeout: 60000 });
    audit.allowConsoleErrorOnce(
      'Failed to load resource: the server responded with a status of 409 (Conflict)',
    );
    await firstEditor.save.click();
    await rejectedResponsePromise;
    await page.getByRole('alert').filter({ hasText: expectedError }).waitFor({ timeout: 30000 });
    await page.unroute(routePattern, rejectStaleEdit);

    if (await firstEditor.save.isDisabled()) {
      throw new Error('Audio save remained disabled after a recoverable conflict');
    }
  }

  const editPages = [{ audit, editor: firstEditor, page }];

  if (proveConcurrentEdit) {
    const concurrentPage = await context.newPage();
    const concurrentAudit = createNativeWorkflowAudit(concurrentPage, 'funkwhale');
    const concurrentEditor = await openAudioEditor(concurrentPage, concurrentAudit);
    editPages.push({ audit: concurrentAudit, editor: concurrentEditor, page: concurrentPage });
  }

  const responsePromises = editPages.map(({ page: editPage }) => editPage.waitForResponse((response) => (
    response.request().method() === 'PUT'
    && new URL(response.url()).pathname === `/api/v1/discovery/native-objects/${statusId}`
  ), { timeout: 60000 }));
  const streamCheckpoints = editPages.map(({ audit: editAudit }) => editAudit.streamCheckpoint());
  const gatedRevisions = [];
  const routes = [];
  let releaseRequests;
  let releaseTimer;
  if (proveConcurrentEdit) {
    const gate = new Promise(resolve => { releaseRequests = resolve; });
    // Bound a missing second submission rather than leaving a routed request
    // parked indefinitely. The response/count assertions still fail that case.
    releaseTimer = setTimeout(releaseRequests, 30000);
    for (const { page: editPage, audit: editAudit } of editPages) {
      editAudit.allowConsoleErrorOnce(
        'Failed to load resource: the server responded with a status of 409 (Conflict)',
      );
      const pattern = `**/api/v1/discovery/native-objects/${statusId}`;
      const handler = async route => {
        if (route.request().method() !== 'PUT') return route.continue();
        gatedRevisions.push(route.request().postDataJSON().expected_updated_at);
        if (gatedRevisions.length === editPages.length) releaseRequests();
        await gate;
        await route.continue();
      };
      await editPage.route(pattern, handler);
      routes.push({ page: editPage, pattern, handler });
    }
  }
  let responses;
  try {
    await Promise.all(editPages.map(({ editor }) => editor.save.click()));
    responses = await Promise.all(responsePromises);
  } finally {
    if (releaseRequests) releaseRequests();
    clearTimeout(releaseTimer);
    await Promise.all(routes.map(route => route.page.unroute(route.pattern, route.handler)));
  }
  if (proveConcurrentEdit && (
    gatedRevisions.length !== 2
    || typeof gatedRevisions[0] !== 'string'
    || gatedRevisions[0].length === 0
    || gatedRevisions[0] !== gatedRevisions[1]
  )) {
    throw new Error('The concurrent audio edits did not submit the same revision');
  }
  const outcomes = classifyAudioEditResponses(responses.map(response => response.status()), proveConcurrentEdit);
  const statuses = [];

  for (const index of outcomes.accepted) {
    const response = responses[index];
    const status = await responseJson(response);
    const serialized = JSON.stringify(status);
    if (String(status.id) !== statusId || !serialized.includes(editedTrackTitle) ||
        !serialized.includes(editedArtist) || !serialized.includes(editedAlbum)) {
      throw new Error('Edited audio response did not retain the revised music metadata');
    }
    statuses.push(status);
  }

  await Promise.all(editPages.map(({ audit: editAudit }, index) => (
    editAudit.requireStreamUpdate(streamCheckpoints[index], 'edited audio metadata')
  )));
  await Promise.all(editPages.map(({ page: editPage }) => (
    editPage.getByText(editedArtist, { exact: true }).waitFor({ timeout: 30000 })
  )));

  const conflictRetries = [];
  for (const index of outcomes.conflicts) {
    const entry = editPages[index];
    const rejected = await responseJson(responses[index]);
    if (typeof rejected.error !== 'string' || !rejected.error.trim()) {
      throw new Error('The stale audio edit did not return a useful conflict message');
    }
    await entry.page.getByRole('alert').filter({ hasText: rejected.error }).waitFor({ timeout: 30000 });
    const cancel = entry.editor.editor.getByRole('button', { name: 'Cancel', exact: true });
    await entry.audit.requireVisibleControl('Close conflicting audio draft', cancel);
    await cancel.click();
    const editor = await openAudioEditor(entry.page, entry.audit, { navigate: false, review: true });
    const responsePromise = entry.page.waitForResponse(response => (
      response.request().method() === 'PUT'
      && new URL(response.url()).pathname === `/api/v1/discovery/native-objects/${statusId}`
    ), { timeout: 60000 });
    await editor.save.click();
    const response = await responsePromise;
    if (!response.ok()) throw new Error(`Retrying the reviewed audio edit returned HTTP ${response.status()}`);
    const status = await responseJson(response);
    if (String(status.id) !== statusId || !JSON.stringify(status).includes(editedTrackTitle)) {
      throw new Error('The reviewed audio retry returned the wrong track');
    }
    conflictRetries.push(response.status());
  }

  const credentialsAfterEdit = await responseJson(await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  }));
  if (Number(credentialsAfterEdit.statuses_count || 0) !== statusCountBefore) {
    throw new Error('Editing audio unexpectedly published another status');
  }

  for (const { page: editPage, audit: editAudit } of editPages.slice(1)) {
    await editAudit.directPass('edit-audio-metadata');
    editAudit.finish(['edit-audio-metadata']);
    await editPage.close();
  }

  await audit.directPass('edit-audio-metadata');
  audit.finish(['edit-audio-metadata']);

  return {
    concurrentStatuses: responses.map(response => response.status()),
    conflictRetries,
    editedAlbum,
    editedArtist,
    editedTrackTitle,
    expectedError,
    localAudioId: String(statuses[0].id),
  };
}

async function deleteLocalAudio(page, audit) {
  await openTrackStatus(page);
  await page.getByText(trackTitle, { exact: false }).first().waitFor({ timeout: 30000 });
  const actions = page.getByRole('button', { name: 'More', exact: true }).first();
  await audit.requireVisibleControl('More audio actions', actions);
  await audit.requireNaturalInstrument('audio actions menu', actions);
  await actions.click();
  const deleteAudio = page.getByRole('menuitem', { name: 'Delete', exact: true }).first();
  await audit.requireVisibleControl('Delete audio', deleteAudio);
  await deleteAudio.click();
  const confirmation = page.getByRole('dialog').filter({ hasText: /Delete post/ }).first();
  await confirmation.waitFor({ timeout: 30000 });
  const confirmDelete = confirmation.getByRole('button', { name: 'Delete', exact: true });
  await audit.requireVisibleControl('Confirm audio deletion', confirmDelete);
  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'DELETE'
    && new URL(response.url()).pathname === `/api/v1/statuses/${statusId}`
  ), { timeout: 30000 });
  const streamCheckpoint = audit.streamCheckpoint();
  await confirmDelete.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Deleting the local audio returned HTTP ${response.status()}`);
  await audit.requireStreamUpdate(streamCheckpoint, 'deleted audio');
  const deleted = await fetch(`${site}/api/v1/statuses/${statusId}`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (deleted.status !== 404) throw new Error(`Deleted audio remained available with HTTP ${deleted.status}`);
  await audit.directPass('delete-audio');
  audit.finish(['delete-audio']);

  return { deletedAudioId: statusId };
}

async function main() {
  requireEnvironment();

  const verify = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (!verify.ok) throw new Error(`Credential verification returned ${verify.status}`);
  const account = await verify.json();
  if (!account.id || !account.url) throw new Error('Credential response did not contain an account identity');
  const statusCountBefore = Number(account.statuses_count || 0);

  const authToken = {
    access_token: token,
    token_type: 'Bearer',
    scope: 'read write follow push',
    created_at: Math.floor(Date.now() / 1000),
    me: account.url,
  };
  const auth = {
    tokens: { [token]: authToken },
    users: { [account.url]: { id: String(account.id), url: account.url, access_token: token } },
    me: account.url,
  };

  const browser = await chromium.launch({ headless: true, args: ['--ignore-certificate-errors'] });
  const context = await browser.newContext({ ignoreHTTPSErrors: true });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, 'funkwhale');

  try {
    let result;

    if (action === 'create-library') result = await createLocalLibrary(page, audit);
    else if (action === 'delete') result = await deleteLocalAudio(page, audit);
    else if (action === 'edit') result = await editLocalAudio(context, page, audit, statusCountBefore);
    else if (action === 'follow') result = await followPublisher(page, audit);
    else if (action === 'unfollow') result = await unfollowPublisher(page, audit);
    else if (action === 'play-like') result = await playAndLike(page, audit);
    else if (action === 'publish') result = await publishLocalAudio(page, audit);
    else result = await unlikeTrack(page, audit);

    process.stdout.write(JSON.stringify({ action, ...result }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    console.error(JSON.stringify({
      action,
      bodyText: bodyText.slice(0, 4000),
      error: String(error),
      url: page.url(),
    }));
    process.exitCode = 1;
  } finally {
    await browser.close();
  }
}

main().catch((error) => {
  console.error(error);
  process.exitCode = 1;
});

/* end of unfathomably-funkwhale-workflow-browser.cjs */
