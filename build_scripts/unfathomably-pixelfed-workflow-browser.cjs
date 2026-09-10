/*
 * Project: Unfathomably federation compatibility harness
 * ------------------------------------------------------
 *
 * File: unfathomably-pixelfed-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Prove that Pixelfed interoperability is usable as a photography workflow
 *   through ordinary Unfathomably controls.
 *
 * Responsibilities:
 *
 *   - follow and unfollow a Pixelfed photographer
 *   - publish a described photograph through the native photo creator
 *   - find received photographs and open the standard media lightbox
 *   - favourite, unfavourite, and reply through visible status controls
 *
 * This file intentionally does NOT contain:
 *
 *   - Pixelfed database assertions
 *   - direct local mutation calls that bypass the frontend
 *   - production browser automation
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.PIXELFED_TOKEN;
const action = process.env.PIXELFED_ACTION;
const photographerAcct = process.env.PIXELFED_PHOTOGRAPHER_ACCT;
const photoTitle = process.env.PIXELFED_PHOTO_TITLE;
const photoCaption = process.env.PIXELFED_PHOTO_CAPTION;
const photoDescription = process.env.PIXELFED_PHOTO_DESCRIPTION;
const photoBase64 = process.env.PIXELFED_PHOTO_BASE64;
const statusId = process.env.PIXELFED_STATUS_ID;
const statusAcct = process.env.PIXELFED_STATUS_ACCT;
const replyText = process.env.PIXELFED_REPLY_TEXT;
const editedCaption = process.env.PIXELFED_EDITED_CAPTION;
const interactionTrace = [];
const browserDiagnostics = [];

async function responseJson(response) {
  const text = await response.text();

  try {
    return JSON.parse(text);
  } catch (_error) {
    throw new Error(`Expected JSON from ${response.url()}, received ${text.slice(0, 300)}`);
  }
}

function requireEnvironment() {
  const actions = ['follow', 'create', 'edit', 'browse-interact', 'unlike', 'unfollow'];
  if (!site || !token || !photographerAcct || !actions.includes(action)) {
    throw new Error('Pixelfed browser workflow environment is incomplete');
  }

  if (action === 'create' && (!photoTitle || !photoCaption || !photoDescription || !photoBase64)) {
    throw new Error('Pixelfed photo creation requires a title, caption, description, and image');
  }

  if (['edit', 'browse-interact', 'unlike'].includes(action) && (!photoTitle || !statusId || !statusAcct)) {
    throw new Error(`Pixelfed ${action} workflow requires a local photo status identity`);
  }

  if (action === 'edit' && !editedCaption) {
    throw new Error('Pixelfed photo editing requires a revised caption');
  }

  if (action === 'browse-interact' && (!photoDescription || !replyText)) {
    throw new Error('Pixelfed photo interaction requires image description and reply text');
  }
}

async function openPhotographer(page) {
  await page.goto(`${site}/@${photographerAcct}`, { waitUntil: 'domcontentloaded', timeout: 60000 });
  await page.locator('body').waitFor({ state: 'visible', timeout: 30000 });
  await page.getByRole('button', { name: /^(Follow|Unfollow)$/ }).first().waitFor({
    state: 'visible',
    timeout: 30000,
  });
}

async function followPhotographer(page, audit) {
  await openPhotographer(page);
  const follow = page.getByRole('button', { name: /^Follow$/ }).first();
  await audit.requireVisibleControl('Follow Pixelfed photographer', follow);
  await audit.requireNaturalInstrument('photographer profile controls', follow);
  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && /\/api\/v1\/accounts\/[^/]+\/follow$/.test(new URL(response.url()).pathname)
  ), { timeout: 30000 });

  await follow.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Following the Pixelfed photographer returned HTTP ${response.status()}`);

  const relationship = await responseJson(response);
  if (!relationship.following && !relationship.requested) throw new Error('Pixelfed follow did not create a relationship');

  audit.pass('find-photographer');
  await audit.directPass('follow-photographer');
  audit.finish(['find-photographer', 'follow-photographer']);
  return { relationship };
}

async function unfollowPhotographer(page, audit) {
  await openPhotographer(page);
  const unfollow = page.getByRole('button', { name: /^Unfollow$/ }).first();
  await audit.requireVisibleControl('Unfollow Pixelfed photographer', unfollow);
  await audit.requireNaturalInstrument('photographer profile controls', unfollow);
  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && /\/api\/v1\/accounts\/[^/]+\/unfollow$/.test(new URL(response.url()).pathname)
  ), { timeout: 30000 });

  await unfollow.click();

  const confirm = page.getByRole('dialog').getByRole('button', { name: /^Unfollow$/ });
  if (await confirm.isVisible({ timeout: 1000 }).catch(() => false)) {
    await confirm.click();
  }

  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Unfollowing the Pixelfed photographer returned HTTP ${response.status()}`);

  const relationship = await responseJson(response);
  if (relationship.following || relationship.requested) throw new Error('Pixelfed unfollow left an active relationship');

  await audit.directPass('unfollow-photographer');
  audit.finish(['unfollow-photographer']);
  return { relationship };
}

async function createPhoto(page, audit) {
  await page.goto(`${site}/worlds/photo?view=create`, { waitUntil: 'domcontentloaded', timeout: 60000 });
  await page.getByText('Choose at least one photograph before publishing.', { exact: false }).waitFor({ timeout: 30000 });

  const photoFileInputs = page.locator('input[type="file"][accept="image/*"]');
  if (await photoFileInputs.count() !== 1) throw new Error('Native photo creator did not expose one image chooser');
  const fileInput = photoFileInputs.first();
  const photoEditor = fileInput.locator('xpath=ancestor::form[1]');

  const uploadResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && new URL(response.url()).pathname === '/api/v1/media'
  ), { timeout: 30000 });
  await fileInput.setInputFiles({
    name: 'unfathomably-pixelfed-workflow.png',
    mimeType: 'image/png',
    buffer: Buffer.from(photoBase64, 'base64'),
  });
  const uploadResponse = await uploadResponsePromise;
  if (!uploadResponse.ok()) throw new Error(`Uploading the photo returned HTTP ${uploadResponse.status()}`);

  const description = page.getByPlaceholder('Describe this file or image for people who cannot inspect it').first();
  await audit.requireVisibleControl('Photo description', description);
  await description.fill(photoDescription);

  const title = page.getByLabel('Photo story title', { exact: true });
  const caption = page.getByLabel('Caption', { exact: true });
  await audit.requireVisibleControl('Photo story title', title);
  await audit.requireVisibleControl('Photo caption', caption);
  await audit.requireNaturalInstrument('photo editor', photoEditor);
  await title.fill(photoTitle);
  await caption.fill(photoCaption);

  const publish = page.getByRole('button', { name: /^Publish photos$/ });
  await audit.requireVisibleControl('Publish photos', publish);
  const publishResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && new URL(response.url()).pathname === '/api/v1/discovery/native-objects'
  ), { timeout: 30000 });
  const streamCheckpoint = audit.streamCheckpoint();

  await publish.click();
  const publishResponse = await publishResponsePromise;
  if (!publishResponse.ok()) throw new Error(`Publishing the photograph returned HTTP ${publishResponse.status()}`);

  const status = await responseJson(publishResponse);
  if (!status.id || !(status.media_attachments || []).length) {
    throw new Error('Native photo creator did not return a status with media');
  }
  await audit.requireStreamUpdate(streamCheckpoint, 'published photograph');

  audit.pass('choose-photo-file');
  audit.pass('describe-photo');
  await audit.directPass('publish-photo');
  audit.finish(['choose-photo-file', 'describe-photo', 'publish-photo']);

  return { status };
}

async function openPhotoStatus(page) {
  await page.goto(`${site}/@${statusAcct}/posts/${statusId}`, {
    waitUntil: 'domcontentloaded',
    timeout: 60000,
  });
  await page.getByText(photoTitle, { exact: false }).first().waitFor({ timeout: 30000 });
}

async function editPhoto(page, audit) {
  await openPhotoStatus(page);

  const more = page.getByRole('button', { name: /^More$/ }).first();
  await audit.requireVisibleControl('Open photograph actions', more);
  await more.click();

  const edit = page.getByRole('menuitem', { name: /^Edit$/ }).first();
  await audit.requireVisibleControl('Edit photograph', edit);
  await edit.click();

  const dialog = page.getByRole('dialog').filter({ hasText: 'Edit post' }).first();
  await dialog.waitFor({ state: 'visible', timeout: 30000 });
  await audit.requireNaturalInstrument('photo editor', dialog);

  // The edit dialog also contains attachment-description textboxes. Select the
  // Lexical compose surface explicitly so editing a caption cannot be confused
  // with updating image alt text as the dialog grows new media controls.
  const editor = dialog.locator('[contenteditable="true"]').first();
  const save = dialog.getByRole('button', { name: /^Save changes$/ });
  await audit.requireVisibleControl('Photograph caption editor', editor);
  await audit.requireVisibleControl('Save photograph changes', save);
  await editor.fill(editedCaption);

  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'PUT'
      && new URL(response.url()).pathname === `/api/v1/statuses/${statusId}`
  ), { timeout: 30000 });
  const streamCheckpoint = audit.streamCheckpoint();
  await save.click();

  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Editing the photograph returned HTTP ${response.status()}`);
  const status = await responseJson(response);
  if (!String(status.content || '').includes(editedCaption)) {
    throw new Error('Edited photograph response did not contain the revised caption');
  }

  await audit.requireStreamUpdate(streamCheckpoint, 'edited photograph');
  await audit.directPass('edit-photo-caption');
  audit.finish(['edit-photo-caption']);
  return { status };
}

async function browseAndInteract(page, audit) {
  await page.goto(`${site}/worlds/photo`, { waitUntil: 'domcontentloaded', timeout: 60000 });

  const searchTab = page.getByRole('tab', { name: /^Search$/ }).first();
  await searchTab.waitFor({ state: 'visible', timeout: 30000 });
  await audit.requireVisibleControl('Open photograph search', searchTab);
  await searchTab.click();
  await page.waitForURL(/\/worlds\/photo\?view=search(?:&|$)/, { timeout: 30000 });

  const moreWays = page.getByText('More ways to find things', { exact: true }).first();
  await moreWays.waitFor({ state: 'visible', timeout: 30000 });
  await audit.requireVisibleControl('Open specialist photograph search', moreWays);
  await moreWays.click();

  const search = page.getByLabel('Search known public photographs', { exact: true });
  const submit = page.getByRole('button', { name: /^Search local photographs$/ });
  await search.waitFor({ state: 'visible', timeout: 30000 });
  await audit.requireVisibleControl('Search known public photographs', search);
  await audit.requireVisibleControl('Search local photographs', submit);
  await search.fill(photoTitle);
  await submit.click();

  const title = page.getByText(photoTitle, { exact: false }).first();
  await title.waitFor({ timeout: 30000 });
  const galleryLink = page.getByRole('link', { name: /^Open and interact here$/ }).first();
  await audit.requireVisibleControl('Open photograph locally', galleryLink);
  await galleryLink.click();
  await page.waitForFunction(
    (expectedPath) => window.location.pathname === expectedPath,
    `/posts/${statusId}`,
    { timeout: 30000 },
  );
  await galleryLink.waitFor({ state: 'detached', timeout: 60000 });
  interactionTrace.push({ step: 'status-open', url: page.url() });
  await page.getByText(photoTitle, { exact: false }).first().waitFor({ timeout: 60000 });
  audit.pass('discover-photograph-by-title');

  const image = page.getByAltText(photoDescription, { exact: true }).first();
  await image.waitFor({ state: 'visible', timeout: 30000 });
  interactionTrace.push({
    step: 'image-selected',
    url: page.url(),
    element: await image.evaluate((node) => {
      const anchor = node.closest('a');

      return {
        anchorHref: anchor?.getAttribute('href') || null,
        anchorTarget: anchor?.getAttribute('target') || null,
        tagName: node.tagName,
      };
    }),
  });
  await audit.requireNaturalInstrument('photo lightbox', image);
  await image.click();
  await page.waitForTimeout(250);
  interactionTrace.push({
    step: 'image-clicked',
    closeControls: await page.getByRole('button', { name: /^Close$/ }).count(),
    history: await page.evaluate(() => window.__nativeWorkflowHistoryTrace || []),
    modal: await page.evaluate(() => window.__nativeWorkflowModalTrace || []),
    url: page.url(),
  });
  const closeLightbox = page.getByRole('button', { name: /^Close$/ }).first();
  await closeLightbox.waitFor({ state: 'visible', timeout: 30000 });
  await audit.requireVisibleControl('Photo lightbox', closeLightbox);
  await audit.directPass('open-photo-lightbox');
  await closeLightbox.click();

  const like = page.getByRole('button', { name: /^(Like|Unlike)$/ }).first();
  await audit.requireVisibleControl('Favourite Pixelfed photograph', like);
  await audit.requireNaturalInstrument('photo action bar', like);
  const favouritePath = `/api/v1/statuses/${statusId}/favourite`;
  const favouriteRoute = `**${favouritePath}`;
  const recoverableErrors = [];
  const concurrentErrors = [];

  audit.allowConsoleErrorOnce('Failed to load resource: the server responded with a status of 409 (Conflict)');
  await page.route(favouriteRoute, async (route) => {
    await route.fulfill({
      status: 409,
      contentType: 'application/json',
      body: JSON.stringify({ error: 'This reaction changed elsewhere. Try again.' }),
    });
  });

  const rejectedResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && new URL(response.url()).pathname === `/api/v1/statuses/${statusId}/favourite`
  ), { timeout: 30000 });
  await like.click();
  const rejectedResponse = await rejectedResponsePromise;
  if (rejectedResponse.status() !== 409) {
    throw new Error(`Expected a recoverable photograph reaction conflict, received HTTP ${rejectedResponse.status()}`);
  }

  const visibleError = page.getByRole('alert').filter({ hasText: 'This reaction changed elsewhere. Try again.' }).first();
  await visibleError.waitFor({ state: 'visible', timeout: 30000 });
  recoverableErrors.push('reaction-conflict');
  await page.unroute(favouriteRoute);

  let releaseRetry;
  let markRetryHeld;
  const retryGate = new Promise((resolve) => { releaseRetry = resolve; });
  const retryHeld = new Promise((resolve) => { markRetryHeld = resolve; });

  await page.route(favouriteRoute, async (route) => {
    markRetryHeld();
    await retryGate;
    await route.continue();
  });

  const retryResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && new URL(response.url()).pathname === favouritePath
  ), { timeout: 30000 });
  await page.getByRole('button', { name: /^Like$/ }).first().click();
  await retryHeld;

  const concurrentPage = await page.context().newPage();
  let concurrentError;
  try {
    await openPhotoStatus(concurrentPage);
    const concurrentLike = concurrentPage.getByRole('button', { name: /^Like$/ }).first();
    await concurrentLike.waitFor({ state: 'visible', timeout: 30000 });
    const concurrentResponsePromise = concurrentPage.waitForResponse((response) => (
      response.request().method() === 'POST' && new URL(response.url()).pathname === favouritePath
    ), { timeout: 30000 });
    const streamCheckpoint = audit.streamCheckpoint();
    await concurrentLike.click();
    const concurrentResponse = await concurrentResponsePromise;
    if (!concurrentResponse.ok()) {
      concurrentErrors.push(`HTTP ${concurrentResponse.status()}`);
      throw new Error(`Concurrent photograph reaction returned HTTP ${concurrentResponse.status()}`);
    }

    await audit.requireStreamUpdate(streamCheckpoint, 'concurrent photograph reaction');
  } catch (error) {
    concurrentError = error;
  } finally {
    releaseRetry();
    await concurrentPage.close();
  }

  const retryResponse = await retryResponsePromise;
  await page.unroute(favouriteRoute);
  if (concurrentError) throw concurrentError;
  if (!retryResponse.ok()) throw new Error(`Retrying the photograph reaction returned HTTP ${retryResponse.status()}`);
  const status = await responseJson(retryResponse);
  if (status.favourited !== true) throw new Error('Pixelfed photograph did not become favourited');

  await audit.directPass('retry-reaction-after-visible-error');
  audit.pass('concurrent-reaction');

  const resetResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST'
      && new URL(response.url()).pathname === `/api/v1/statuses/${statusId}/unfavourite`
  ), { timeout: 30000 });
  await like.click();
  const resetResponse = await resetResponsePromise;
  if (!resetResponse.ok()) throw new Error(`Resetting the photograph reaction returned HTTP ${resetResponse.status()}`);
  const resetStatus = await responseJson(resetResponse);
  if (resetStatus.favourited !== false) throw new Error('Pixelfed photograph reaction did not reset');

  const favouriteResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && new URL(response.url()).pathname === favouritePath
  ), { timeout: 30000 });
  await like.click();
  const favouriteResponse = await favouriteResponsePromise;
  if (!favouriteResponse.ok()) throw new Error(`Favouriting the photograph returned HTTP ${favouriteResponse.status()}`);
  const favouriteStatus = await responseJson(favouriteResponse);
  if (favouriteStatus.favourited !== true) throw new Error('Pixelfed photograph did not return to favourited state');
  await audit.directPass('favourite-through-visible-status');

  const reply = page.getByRole('button', { name: /^Reply$/ }).first();
  await audit.requireVisibleControl('Reply to Pixelfed photograph', reply);
  await reply.click();
  const editor = page.getByRole('textbox').last();
  await audit.requireVisibleControl('Photograph reply editor', editor);
  const discussion = page.getByRole('dialog').filter({ has: editor }).last();
  await discussion.waitFor({ state: 'visible', timeout: 30000 });
  await audit.requireNaturalInstrument('photo discussion', discussion);
  await editor.fill(replyText);

  const publish = page.getByRole('button', { name: /^Post!?$/ }).last();
  await audit.requireVisibleControl('Publish photograph reply', publish);
  const replyResponsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && new URL(response.url()).pathname === '/api/v1/statuses'
  ), { timeout: 30000 });
  const replyStreamCheckpoint = audit.streamCheckpoint();
  await publish.click();
  const replyResponse = await replyResponsePromise;
  if (!replyResponse.ok()) throw new Error(`Publishing the photograph reply returned HTTP ${replyResponse.status()}`);

  const replyStatus = await responseJson(replyResponse);
  interactionTrace.push({
    step: 'reply-published',
    reply: {
      id: replyStatus.id,
      inReplyToId: replyStatus.in_reply_to_id,
      uri: replyStatus.uri,
    },
  });
  await audit.requireStreamUpdate(replyStreamCheckpoint, 'published photograph reply');
  await page.getByText(replyText, { exact: false }).first().waitFor({ timeout: 30000 });
  await audit.directPass('reply-through-visible-status');
  audit.finish([
    'discover-photograph-by-title',
    'open-photo-lightbox',
    'retry-reaction-after-visible-error',
    'concurrent-reaction',
    'favourite-through-visible-status',
    'reply-through-visible-status',
  ]);

  return {
    replyId: String(replyStatus.id),
    replyUri: replyStatus.uri,
    status,
    recoverableErrors,
    concurrentErrors,
  };
}

async function unlikePhoto(page, audit) {
  await openPhotoStatus(page);
  const unlike = page.getByRole('button', { name: /^(Unlike|Remove like)$/ }).first();
  await audit.requireVisibleControl('Unfavourite Pixelfed photograph', unlike);
  await audit.requireNaturalInstrument('photo action bar', unlike);
  const responsePromise = page.waitForResponse((response) => (
    response.request().method() === 'POST' && new URL(response.url()).pathname === `/api/v1/statuses/${statusId}/unfavourite`
  ), { timeout: 30000 });
  await unlike.click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Unfavouriting the photograph returned HTTP ${response.status()}`);

  const status = await responseJson(response);
  if (status.favourited !== false) throw new Error('Pixelfed photograph remained favourited');
  await audit.directPass('unfavourite-through-visible-status');
  audit.finish(['unfavourite-through-visible-status']);
  return { status };
}

async function main() {
  requireEnvironment();
  const verify = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (!verify.ok) throw new Error(`Credential verification returned ${verify.status}`);
  const account = await verify.json();
  if (!account.id || !account.url) throw new Error('Credential response did not contain an account identity');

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
  await context.addInitScript(() => {
    window.__nativeWorkflowModalTrace = [];
    window.__nativeWorkflowThreadTrace = [];
  });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const pendingRequests = new Set();
  page.on('websocket', (socket) => {
    socket.on('framereceived', (frame) => {
      if (typeof frame.payload !== 'string') return;

      try {
        const event = JSON.parse(frame.payload);
        if (!['update', 'status.update'].includes(event.event)) return;

        const streamedStatus = JSON.parse(event.payload);
        interactionTrace.push({
          step: 'streamed-status',
          event: event.event,
          id: streamedStatus.id || null,
          inReplyToId: streamedStatus.in_reply_to_id || null,
          content: String(streamedStatus.content || '').slice(0, 160),
        });

        if (interactionTrace.length > 40) interactionTrace.splice(0, interactionTrace.length - 40);
      } catch (_error) {
        // Other streaming events use different payload shapes and are audited elsewhere.
      }
    });
  });
  page.on('request', (request) => pendingRequests.add(request.url()));
  page.on('requestfinished', (request) => pendingRequests.delete(request.url()));
  page.on('requestfailed', (request) => pendingRequests.delete(request.url()));
  page.on('response', async (response) => {
    const path = new URL(response.url()).pathname;
    if (
      response.request().method() === 'GET'
        && path === `/api/v1/statuses/${statusId}`
    ) {
      try {
        const payload = await responseJson(response);
        interactionTrace.push({
          step: 'status-response',
          status: response.status(),
          authenticated: Boolean(response.request().headers().authorization),
          favourited: payload.favourited,
          favouritesCount: payload.favourites_count,
        });
      } catch (error) {
        interactionTrace.push({
          step: 'status-response-error',
          status: response.status(),
          error: String(error),
        });
      }

      return;
    }

    if (!path.includes(`/api/v1/statuses/${statusId}/context`)) return;

    try {
      const payload = await responseJson(response);
      const statuses = Array.isArray(payload)
        ? payload
        : [...(payload.ancestors || []), ...(payload.descendants || [])];

      interactionTrace.push({
        step: 'context-response',
        path,
        status: response.status(),
        ids: statuses.map((status) => status.id),
      });
    } catch (error) {
      interactionTrace.push({
        step: 'context-response-error',
        path,
        status: response.status(),
        error: String(error),
      });
    }
  });
  page.on('console', (message) => {
    if (['error', 'warning'].includes(message.type())) {
      browserDiagnostics.push({ type: `console.${message.type()}`, text: message.text() });
    }
  });
  page.on('pageerror', (error) => {
    browserDiagnostics.push({ type: 'pageerror', text: String(error) });
  });
  const audit = createNativeWorkflowAudit(page, 'pixelfed');

  try {
    let result;
    if (action === 'follow') result = await followPhotographer(page, audit);
    else if (action === 'unfollow') result = await unfollowPhotographer(page, audit);
    else if (action === 'create') result = await createPhoto(page, audit);
    else if (action === 'edit') result = await editPhoto(page, audit);
    else if (action === 'browse-interact') result = await browseAndInteract(page, audit);
    else result = await unlikePhoto(page, audit);
    process.stdout.write(JSON.stringify({ action, ...result }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    const domDiagnostics = await page.evaluate(() => ({
      buttons: Array.from(document.querySelectorAll('button')).map((button) => ({
        ariaLabel: button.getAttribute('aria-label'),
        text: button.textContent?.trim().slice(0, 80) || '',
        title: button.getAttribute('title'),
      })).filter((button) => button.ariaLabel || button.text || button.title).slice(-40),
      dialogs: document.querySelectorAll('[role="dialog"]').length,
      dialogHtml: document.querySelector('[role="dialog"]')?.innerHTML.slice(0, 5000) || '',
      mediaModals: document.querySelectorAll('.media-modal').length,
      modalOverlays: document.querySelectorAll('#modal-overlay').length,
      threadTrace: window.__nativeWorkflowThreadTrace || [],
    })).catch(() => null);
    const moduleDiagnostics = await page.evaluate(async () => {
      const resource = performance.getEntriesByType('resource')
        .map((entry) => entry.name)
        .find((url) => url.includes('/media-modal-'));

      if (!resource) return { resource: null, resolved: false };

      return Promise.race([
        import(resource).then((module) => ({
          exports: Object.keys(module),
          resource,
          resolved: true,
        })).catch((moduleError) => ({
          error: String(moduleError),
          resource,
          resolved: false,
        })),
        new Promise((resolve) => window.setTimeout(() => resolve({ resource, resolved: false, timeout: true }), 5000)),
      ]);
    }).catch((moduleError) => ({ error: String(moduleError), resolved: false }));
    console.error(JSON.stringify({
      action,
      bodyText: bodyText.slice(0, 4000),
      browserDiagnostics,
      domDiagnostics,
      error: String(error),
      interactionTrace,
      moduleDiagnostics,
      pendingRequests: Array.from(pendingRequests).slice(0, 80),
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

/* end of unfathomably-pixelfed-workflow-browser.cjs */
