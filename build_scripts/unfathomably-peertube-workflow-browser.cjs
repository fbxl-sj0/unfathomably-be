/*
 * Project: Unfathomably federation compatibility harness
 * ------------------------------------------------------
 *
 * File: unfathomably-peertube-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Prove that PeerTube federation is usable through ordinary visible
 *   Unfathomably controls rather than through direct API calls.
 *
 * Responsibilities:
 *
 *   - follow and unfollow a PeerTube channel from its local group page
 *   - discover a received video by title
 *   - start the video in the guarded local player
 *   - publish a local video through the file-first Worlds editor
 *   - revise an authored video through the visible metadata editor
 *   - prove visible edit failure, retry, and concurrent-tab convergence
 *   - delete an authored video through the visible status actions menu
 *   - like, dislike, and reply through the normal status controls
 *   - report browser, request, and workflow failures to the smoke harness
 *
 * This file intentionally does NOT contain:
 *
 *   - PeerTube database assertions
 *   - direct mutation calls that bypass the frontend
 *   - production browser automation
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.PEERTUBE_TOKEN;
const action = process.env.PEERTUBE_ACTION;
const groupId = process.env.PEERTUBE_GROUP_ID;
const title = process.env.PEERTUBE_VIDEO_TITLE;
const statusId = process.env.PEERTUBE_STATUS_ID;
const statusAcct = process.env.PEERTUBE_STATUS_ACCT;
const expectedEmbedOrigin = process.env.PEERTUBE_EMBED_ORIGIN;
const replyText = process.env.PEERTUBE_REPLY_TEXT;
const uploadFile = process.env.PEERTUBE_UPLOAD_FILE;
const localChannelId = process.env.PEERTUBE_LOCAL_CHANNEL_ID;
const editedTitle = process.env.PEERTUBE_EDITED_VIDEO_TITLE;
const editedCategory = process.env.PEERTUBE_EDITED_CATEGORY;
const proveAdverseEdit = process.env.PEERTUBE_PROVE_ADVERSE_EDIT === '1';
const proveConcurrentEdit = process.env.PEERTUBE_PROVE_CONCURRENT_EDIT === '1';
const workflowPlatform = process.env.VIDEO_WORKFLOW_PLATFORM || 'peertube';

/* ------------------------------------------------------------------------- */
/* Response helpers                                                          */
/* ------------------------------------------------------------------------- */

async function asJson(response) {
  const text = await response.text();

  try {
    return JSON.parse(text);
  } catch (_error) {
    throw new Error(`Expected JSON from ${response.url()}, received ${text.slice(0, 300)}`);
  }
}

function requireEnvironment() {
  const actions = ['delete', 'edit', 'follow', 'interact', 'publish', 'unlike', 'dislike', 'undislike', 'leave'];

  if (!site || !token || !actions.includes(action)) {
    throw new Error('PeerTube browser workflow environment is incomplete');
  }

  if (['follow', 'leave'].includes(action) && !groupId) {
    throw new Error(`PeerTube ${action} workflow requires a local group id`);
  }

  if (['interact', 'unlike', 'dislike', 'undislike'].includes(action) && (!statusId || !statusAcct)) {
    throw new Error(`PeerTube ${action} workflow requires a local status identity`);
  }

  if (action === 'interact' && (!title || !expectedEmbedOrigin || !replyText)) {
    throw new Error('PeerTube interaction workflow requires video discovery, playback, and reply data');
  }

  if (action === 'publish' && (!title || !uploadFile || !localChannelId)) {
    throw new Error('PeerTube publishing workflow requires a video file and selected local channel');
  }

  if (action === 'publish' && (!title || !uploadFile)) {
    throw new Error('PeerTube publishing workflow requires a video title and mounted media file');
  }

  if (action === 'edit' && (!title || !statusId || !statusAcct || !editedTitle || !editedCategory)) {
    throw new Error('PeerTube editing workflow requires the authored video and revised visible metadata');
  }

  if (action === 'delete' && (!title || !statusId || !statusAcct)) {
    throw new Error('PeerTube deletion workflow requires the authored video identity');
  }
}

/* ------------------------------------------------------------------------- */
/* Visible workflow actions                                                  */
/* ------------------------------------------------------------------------- */

async function openLocalStatus(page) {
  await page.goto(`${site}/@${statusAcct}/posts/${statusId}`, {
    waitUntil: 'domcontentloaded',
    timeout: 60000,
  });
  await page.locator('body').waitFor({ state: 'visible', timeout: 30000 });
}

async function clickStatusMutation(page, audit, label, endpoint, expectedState) {
  const control = page.getByRole('button', { name: label }).first();
  await audit.requireVisibleControl(String(label), control);

  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && response.url().includes(endpoint)
  ), { timeout: 30000 });

  await control.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`${String(label)} returned HTTP ${response.status()}`);

  const status = await asJson(response);
  if (expectedState && !expectedState(status)) {
    throw new Error(`${String(label)} returned an unexpected status state`);
  }

  return status;
}

async function followChannel(page, audit) {
  await page.goto(`${site}/group/${groupId}`, { waitUntil: 'domcontentloaded', timeout: 60000 });

  const join = page.getByRole('button', { name: /^(Join Group|Request Access)$/ }).first();
  await audit.requireVisibleControl('Join PeerTube channel', join);
  await audit.requireNaturalInstrument('channel profile controls', join);

  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    response.url().includes(`/api/v1/groups/${groupId}/join`)
  ), { timeout: 30000 });

  await join.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Following the PeerTube channel returned HTTP ${response.status()}`);

  const relationship = await asJson(response);
  if (!relationship.member && !relationship.requested) {
    throw new Error('Following the PeerTube channel did not create a membership or request');
  }

  audit.pass('find-channel');
  await audit.directPass('follow-channel');
  audit.finish(['find-channel', 'follow-channel']);

  return { relationship };
}

async function leaveChannel(page, audit) {
  await page.goto(`${site}/group/${groupId}`, { waitUntil: 'domcontentloaded', timeout: 60000 });

  const leave = page.getByRole('button', { name: /^Leave Group$/ }).first();
  await audit.requireVisibleControl('Leave PeerTube channel', leave);
  await audit.requireNaturalInstrument('channel profile controls', leave);
  await leave.click();

  const confirm = page.getByRole('button', { name: /^Leave$/ }).last();
  await audit.requireVisibleControl('Confirm leaving PeerTube channel', confirm);

  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    response.url().includes(`/api/v1/groups/${groupId}/leave`)
  ), { timeout: 30000 });

  await confirm.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Leaving the PeerTube channel returned HTTP ${response.status()}`);

  const relationship = await asJson(response);
  if (relationship.member || relationship.requested) {
    throw new Error('Leaving the PeerTube channel left an active membership or request');
  }

  await audit.directPass('leave-channel');
  audit.finish(['leave-channel']);

  return { relationship };
}

async function discoverAndInteract(page, audit) {
  await page.goto(`${site}/worlds/video`, { waitUntil: 'domcontentloaded', timeout: 60000 });

  const searchTab = page.getByRole('tab', { name: 'Search', exact: true });
  await audit.requireVisibleControl('Open video search', searchTab);
  await searchTab.click();

  const search = page.getByLabel('Search this world', { exact: true });
  const searchForm = search.locator('xpath=ancestor::form[1]');
  const submit = searchForm.getByRole('button', { name: /^Search$/ });
  await audit.requireVisibleControl('Search this video world', search);
  await audit.requireVisibleControl('Submit video-world search', submit);
  await search.fill(title);
  await submit.click();

  await page.getByText(title, { exact: false }).first().waitFor({ timeout: 30000 });
  const viewHere = page.getByRole('link', { name: /^View here$/ }).first();
  await audit.requireVisibleControl('Open video locally', viewHere);
  await viewHere.click();
  await page.waitForURL(new RegExp(`/posts/${statusId}(?:$|[?#])`), { timeout: 30000 });

  const video = page.locator('video').first();
  await video.waitFor({ state: 'visible', timeout: 30000 });
  const videoPlayer = video.locator('xpath=ancestor::div[.//button[@aria-label="Play"]][1]');
  await audit.requireNaturalInstrument('video player', videoPlayer);
  await audit.confirmNaturalInstrumentSurface('video player', video);

  const mediaUrl = await video.evaluate((element) => (
    element.currentSrc || element.querySelector('source')?.src || ''
  ));
  if (!mediaUrl) throw new Error('Local PeerTube player did not expose a media source');

  const mediaOrigin = new URL(mediaUrl).origin;
  const allowedMediaOrigins = [new URL(site).origin, new URL(expectedEmbedOrigin).origin];
  if (!allowedMediaOrigins.includes(mediaOrigin)) {
    throw new Error(`Local PeerTube player used an unexpected media origin: ${mediaUrl}`);
  }

  const posterUrl = await video.getAttribute('poster');
  if (posterUrl && new URL(posterUrl, site).href === new URL(mediaUrl, site).href) {
    throw new Error('Local PeerTube player treated its playable video as an image poster');
  }

  const play = page.getByRole('button', { name: /^Play$/ }).first();
  await audit.requireVisibleControl('Play local PeerTube video', play);
  await play.click();
  await page.waitForFunction((element) => (
    element instanceof HTMLVideoElement &&
    element.readyState >= 2 &&
    (!element.paused || element.currentTime > 0 || element.ended)
  ), await video.elementHandle(), { timeout: 30000 });

  audit.pass('discover-video-by-title');
  await audit.directPass('play-video-in-local-player');

  const like = page.getByRole('button', { name: /^Like$/ }).first();
  await audit.requireNaturalInstrument('video action bar', like);
  await clickStatusMutation(
    page,
    audit,
    /^Like$/,
    `/api/v1/statuses/${statusId}/favourite`,
    (status) => status.favourited === true,
  );
  await audit.directPass('like-through-visible-status');

  const reply = page.getByRole('button', { name: /^Reply$/ }).first();
  await audit.requireVisibleControl('Reply to PeerTube video', reply);
  await reply.click();

  const editor = page.getByRole('textbox').last();
  await audit.requireVisibleControl('PeerTube discussion editor', editor);
  const publish = page.getByRole('button', { name: /^Post!?$/ }).last();
  const discussion = page.getByRole('dialog').filter({ visible: true }).last();
  await audit.requireNaturalInstrument('video discussion', discussion);
  await editor.fill(replyText);
  await audit.requireVisibleControl('Publish PeerTube reply', publish);

  const replyResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    new URL(response.url()).pathname === '/api/v1/statuses'
  ), { timeout: 30000 });

  await publish.click();
  const replyResponse = await replyResponsePromise;
  if (!replyResponse.ok()) throw new Error(`Publishing the PeerTube reply returned HTTP ${replyResponse.status()}`);

  const replyStatus = await asJson(replyResponse);
  await page.getByText(replyText, { exact: false }).first().waitFor({ timeout: 30000 });

  await audit.directPass('reply-through-visible-status');
  audit.finish([
    'discover-video-by-title',
    'play-video-in-local-player',
    'like-through-visible-status',
    'reply-through-visible-status',
  ]);

  return {
    mediaUrl,
    posterUrl: posterUrl || null,
    replyId: String(replyStatus.id),
    replyUri: replyStatus.uri,
  };
}

async function publishLocalVideo(page, audit) {
  await page.goto(`${site}/worlds/video?view=create`, { waitUntil: 'domcontentloaded', timeout: 60000 });

  const fileInput = page.getByLabel('Files and images', { exact: true });
  await fileInput.waitFor({ state: 'attached', timeout: 30000 });
  const editor = fileInput.locator('xpath=ancestor::form[1]');

  const uploadResponsePromise = page.waitForResponse((response) => {
    const path = new URL(response.url()).pathname;
    return response.request().method() === 'POST' && ['/api/v1/media', '/api/v2/media'].includes(path);
  }, { timeout: 60000 });
  await fileInput.setInputFiles(uploadFile);
  const uploadResponse = await uploadResponsePromise;
  if (!uploadResponse.ok()) throw new Error(`Uploading the local video returned HTTP ${uploadResponse.status()}`);

  const titleInput = page.getByPlaceholder('A clear title for the video');
  const description = page.getByPlaceholder('Explain what the video contains, credit participants, and add useful context or chapter notes.');
  const channel = page.getByLabel('Video channel');
  await titleInput.waitFor({ state: 'visible', timeout: 30000 });
  await audit.requireNaturalInstrument('video upload editor', editor);
  await audit.requireVisibleControl('Video title', titleInput);
  await audit.requireVisibleControl('Video description', description);
  await audit.requireVisibleControl('Video channel', channel);
  await titleInput.fill(title);
  await description.fill('A browser-uploaded video used to prove the ordinary Unfathomably authoring workflow.');
  await channel.selectOption(localChannelId);

  const publish = page.getByRole('button', { name: /^Publish video$/ });
  await audit.requireVisibleControl('Publish video', publish);
  await audit.requireAuthenticatedStreamReady();
  const createResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' &&
    new URL(response.url()).pathname === '/api/v1/discovery/native-objects'
  ), { timeout: 60000 });
  const streamCheckpoint = audit.streamCheckpoint();
  await publish.click();
  const createResponse = await createResponsePromise;
  if (!createResponse.ok()) throw new Error(`Publishing the local video returned HTTP ${createResponse.status()}`);

  const status = await asJson(createResponse);
  if (!status.id || !status.uri || !Array.isArray(status.media_attachments) || status.media_attachments.length === 0) {
    throw new Error('Published video response omitted its status identity or uploaded media');
  }

  await page.getByText('Published successfully. Its native actions are available on the item.', { exact: true })
    .waitFor({ timeout: 30000 });
  await audit.requireStreamUpdate(streamCheckpoint, 'published video');
  await audit.directPass('publish-video-with-upload-editor');
  audit.finish(['publish-video-with-upload-editor']);

  return {
    localVideoId: String(status.id),
    localVideoUri: status.uri,
    localVideoChannelId: localChannelId,
  };
}

async function openVideoEditor(page, audit) {
  await openLocalStatus(page);
  await page.getByText(title, { exact: false }).first().waitFor({ timeout: 30000 });

  const reveal = page.getByRole('button', { name: /^Edit video details$/ });
  await audit.requireVisibleControl('Edit video details', reveal);
  await reveal.click();

  const titleInput = page.getByLabel('Video title', { exact: true });
  const category = page.getByLabel('Category', { exact: true });
  const editor = titleInput.locator('xpath=ancestor::form[1]');
  await audit.requireNaturalInstrument('video metadata editor', editor);
  await audit.requireVisibleControl('Video title', titleInput);
  await audit.requireVisibleControl('Video category', category);
  await titleInput.fill(editedTitle);
  await category.fill(editedCategory);

  const save = page.getByRole('button', { name: /^Save video details$/ });
  await audit.requireVisibleControl('Save video details', save);

  return { category, editor, save, titleInput };
}

async function editLocalVideo(context, page, audit, statusCountBefore) {
  const firstEditor = await openVideoEditor(page, audit);
  let expectedError = null;

  if (proveAdverseEdit) {
    expectedError = 'This video changed elsewhere. Review it and try again.';
    audit.allowConsoleErrorOnce('Failed to load resource: the server responded with a status of 409 (Conflict)');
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
    await firstEditor.save.click();
    await rejectedResponsePromise;
    await page.getByRole('alert').filter({ hasText: expectedError }).waitFor({ timeout: 30000 });
    await page.unroute(routePattern, rejectStaleEdit);

    if (await firstEditor.save.isDisabled()) {
      throw new Error('Video save remained disabled after a recoverable conflict');
    }
  }

  const editPages = [{ audit, editor: firstEditor, page }];

  if (proveConcurrentEdit) {
    const concurrentPage = await context.newPage();
    const concurrentAudit = createNativeWorkflowAudit(concurrentPage, workflowPlatform);
    const concurrentEditor = await openVideoEditor(concurrentPage, concurrentAudit);
    editPages.push({ audit: concurrentAudit, editor: concurrentEditor, page: concurrentPage });
  }

  const responsePromises = editPages.map(({ page: editPage }) => editPage.waitForResponse((response) => (
    response.request().method() === 'PUT'
    && new URL(response.url()).pathname === `/api/v1/discovery/native-objects/${statusId}`
  ), { timeout: 60000 }));
  const streamCheckpoints = editPages.map(({ audit: editAudit }) => editAudit.streamCheckpoint());
  await Promise.all(editPages.map(({ editor }) => editor.save.click()));
  const responses = await Promise.all(responsePromises);
  const statuses = [];

  for (const response of responses) {
    if (!response.ok()) throw new Error(`Editing the local video returned HTTP ${response.status()}`);
    const status = await asJson(response);
    const serialized = JSON.stringify(status);
    if (String(status.id) !== statusId || !serialized.includes(editedTitle) || !serialized.includes(editedCategory)) {
      throw new Error('Edited video response did not retain the revised title and category');
    }
    statuses.push(status);
  }

  await Promise.all(editPages.map(({ audit: editAudit }, index) => (
    editAudit.requireStreamUpdate(streamCheckpoints[index], 'edited video metadata')
  )));
  await Promise.all(editPages.map(({ page: editPage }) => (
    editPage.getByText(editedCategory, { exact: false }).first().waitFor({ timeout: 30000 })
  )));

  const credentialsAfterEdit = await asJson(await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  }));
  if (Number(credentialsAfterEdit.statuses_count || 0) !== statusCountBefore) {
    throw new Error('Editing video unexpectedly published another status');
  }

  for (const { page: editPage } of editPages.slice(1)) await editPage.close();

  await audit.directPass('edit-video-details');
  audit.finish(['edit-video-details']);

  return {
    concurrentStatuses: responses.map(response => response.status()),
    editedCategory,
    editedTitle,
    expectedError,
    localVideoId: String(statuses[0].id),
  };
}

async function deleteLocalVideo(page, audit) {
  await openLocalStatus(page);
  await page.getByText(title, { exact: false }).first().waitFor({ timeout: 30000 });
  const actions = page.getByRole('button', { name: 'More', exact: true }).first();
  await audit.requireVisibleControl('More video actions', actions);
  await audit.requireNaturalInstrument('video actions menu', actions);
  await actions.click();
  const deleteVideo = page.getByRole('menuitem', { name: 'Delete', exact: true }).first();
  await audit.requireVisibleControl('Delete video', deleteVideo);
  await deleteVideo.click();
  const confirmation = page.getByRole('dialog').filter({ hasText: /Delete post/ }).first();
  await confirmation.waitFor({ timeout: 30000 });
  const confirmDelete = confirmation.getByRole('button', { name: 'Delete', exact: true });
  await audit.requireVisibleControl('Confirm video deletion', confirmDelete);
  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'DELETE'
    && new URL(response.url()).pathname === `/api/v1/statuses/${statusId}`
  ), { timeout: 30000 });
  const streamCheckpoint = audit.streamCheckpoint();
  await confirmDelete.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Deleting the local video returned HTTP ${response.status()}`);
  await audit.requireStreamUpdate(streamCheckpoint, 'deleted video');
  const deleted = await fetch(`${site}/api/v1/statuses/${statusId}`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (deleted.status !== 404) throw new Error(`Deleted video remained available with HTTP ${deleted.status}`);
  await audit.directPass('delete-video');
  audit.finish(['delete-video']);

  return { deletedVideoId: statusId };
}

async function mutateStatus(page, audit) {
  await openLocalStatus(page);

  const definitions = {
    unlike: {
      label: /^(Unlike|Remove like)$/,
      endpoint: `/api/v1/statuses/${statusId}/unfavourite`,
      state: (status) => status.favourited === false,
      task: 'unlike-through-visible-status',
    },
    dislike: {
      label: /^(Dislike|Disike)$/,
      endpoint: `/api/friendica/statuses/${statusId}/dislike`,
      state: (status) => status.disliked === true,
      task: 'dislike-through-visible-status',
    },
    undislike: {
      label: /^(Undo dislike|Remove dislike|Dislike|Disike)$/,
      endpoint: `/api/friendica/statuses/${statusId}/undislike`,
      state: (status) => status.disliked === false,
      task: 'undislike-through-visible-status',
    },
  };
  const definition = definitions[action];
  const mutationControl = page.getByRole('button', { name: definition.label }).first();
  await mutationControl.waitFor({ state: 'visible', timeout: 60000 });
  await audit.requireNaturalInstrument('video action bar', mutationControl);
  const status = await clickStatusMutation(
    page,
    audit,
    definition.label,
    definition.endpoint,
    definition.state,
  );

  await audit.directPass(definition.task);
  audit.finish([definition.task]);

  return { status };
}

/* ------------------------------------------------------------------------- */
/* Browser lifecycle                                                         */
/* ------------------------------------------------------------------------- */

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
  const audit = createNativeWorkflowAudit(page, workflowPlatform);
  const embedRequests = [];
  page.on('request', (request) => {
    if (request.url().includes('/videos/embed/')) embedRequests.push(request.url());
  });

  try {
    let result;

    if (action === 'follow') {
      result = await followChannel(page, audit);
    } else if (action === 'delete') {
      result = await deleteLocalVideo(page, audit);
    } else if (action === 'edit') {
      result = await editLocalVideo(context, page, audit, statusCountBefore);
    } else if (action === 'leave') {
      result = await leaveChannel(page, audit);
    } else if (action === 'interact') {
      result = await discoverAndInteract(page, audit);
    } else if (action === 'publish') {
      result = await publishLocalVideo(page, audit);
    } else {
      result = await mutateStatus(page, audit);
    }

    process.stdout.write(JSON.stringify({ action, embedRequests, ...result }));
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

/* end of unfathomably-peertube-workflow-browser.cjs */
