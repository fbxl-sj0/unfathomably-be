/*
 * Project: Unfathomably federation compatibility tests
 * File: unfathomably-smithereen-workflow-browser.cjs
 * Purpose: Exercise Smithereen albums and board topics with ordinary FE controls.
 * Responsibilities: Create, edit, discuss and delete in an isolated QA stack.
 * This file does not mutate production, seed peer state or replace stock assertions.
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.SMITHEREEN_TOKEN;
const action = process.env.SMITHEREEN_ACTION;
const groupId = process.env.SMITHEREEN_GROUP_ID;
const groupUri = process.env.SMITHEREEN_GROUP_URI;
const shareActor = process.env.SMITHEREEN_SHARE_ACTOR;
const statusId = process.env.SMITHEREEN_STATUS_ID;
const title = process.env.SMITHEREEN_TITLE;
const body = process.env.SMITHEREEN_BODY;
const allowedActions = new Set([
  'album-create', 'album-edit', 'album-delete', 'topic-create',
  'topic-edit', 'topic-reply', 'topic-delete',
]);

function requireEnvironment() {
  if (!site || !token || !allowedActions.has(action)) throw new Error('Incomplete Smithereen browser environment');
  const origin = new URL(site);
  if (origin.protocol !== 'http:' || !/^qa-[a-z0-9-]+-fe$/.test(origin.hostname)) {
    throw new Error('Smithereen browser writes are restricted to an isolated QA frontend');
  }
  if (action.endsWith('-create') && (!title || !body)) throw new Error('Creation needs a title and body');
  if (!action.endsWith('-create') && !statusId) throw new Error('This action needs an existing local status');
  if (action.endsWith('-edit') && (!title || !body)) throw new Error('Editing needs a revised title and body');
  if (action === 'topic-create' && (!groupId || !groupUri)) throw new Error('Topic creation needs its resolved community');
  if (action === 'topic-reply' && !body) throw new Error('A discussion reply needs text');
}

async function responseJson(response) {
  if (!response.ok()) throw new Error(`Smithereen browser action returned HTTP ${response.status()}: ${await response.text()}`);
  return response.json();
}

function mutationResponse(page, method, pathname) {
  return page.waitForResponse(response => response.request().method() === method
    && new URL(response.url()).pathname === pathname, { timeout: 60000 });
}

async function openStatus(page, audit) {
  await page.goto(`${site}/notice/${statusId}`, { waitUntil: 'domcontentloaded', timeout: 60000 });
  await audit.requireVisibleControl('Post actions', page.getByRole('button', { name: /^More$/ }).first());
  await audit.requireAuthenticatedStreamReady();
}

async function createObject(page, audit, album) {
  if (album) {
    await page.goto(`${site}/worlds/photo?view=create&template=smithereen_album`, { waitUntil: 'domcontentloaded' });
  } else {
    await page.goto(`${site}/group/${groupId}`, { waitUntil: 'domcontentloaded' });
    const start = page.getByRole('link', { name: 'Start discussion topic', exact: true });
    await audit.requireVisibleControl('Start discussion topic from community', start);
    await start.click();
    const destination = page.getByLabel('Community address', { exact: true });
    await destination.waitFor({ state: 'visible', timeout: 60000 });
    if (await destination.inputValue() !== groupUri) throw new Error('Topic creation lost its selected community');
  }
  const titleInput = page.getByLabel(album ? 'Album name' : 'Topic title', { exact: true });
  const bodyInput = page.getByLabel(album ? 'Album description' : 'First post', { exact: true });
  await audit.requireVisibleControl('Native title', titleInput);
  await audit.requireVisibleControl('Native body', bodyInput);
  await audit.requireAuthenticatedStreamReady();
  const instrument = album ? 'album editor' : 'board topic editor';
  await audit.requireNaturalInstrument(instrument, titleInput.locator('xpath=ancestor::form[1]'));
  await titleInput.fill(title);
  await bodyInput.fill(body);
  if (album && shareActor) await page.getByLabel('Share with account (optional)', { exact: true }).fill(shareActor);
  const published = mutationResponse(page, 'POST', '/api/v1/discovery/native-objects');
  const checkpoint = audit.streamCheckpoint();
  await page.getByRole('button', { name: album ? 'Create album' : 'Start topic', exact: true }).click();
  const status = await responseJson(await published);
  if (!status.id || !status.uri) throw new Error('Native creation omitted its status identity');
  await audit.requireStreamUpdate(checkpoint, album ? 'created album' : 'created board topic');
  const view = page.getByRole('link', { name: album ? 'View album' : 'View discussion topic', exact: true });
  await audit.requireVisibleControl('Open created native object', view);
  if (await view.getAttribute('href') !== `/notice/${status.id}`) throw new Error('Creation success linked to another status');
  const task = album ? 'create-photo-album' : 'start-board-topic';
  await audit.directPass(task);
  audit.finish([task]);
  return { status };
}

async function editObject(page, audit, album) {
  await openStatus(page, audit);
  const editLabel = album ? 'Edit album details' : 'Edit discussion topic';
  await page.getByRole('button', { name: editLabel, exact: true }).first().click();
  const editor = page.getByRole('form', { name: editLabel, exact: true });
  await audit.requireNaturalInstrument(album ? 'album details editor' : 'board topic details editor', editor);
  const titleInput = editor.getByLabel(album ? 'Album name' : 'Topic title', { exact: true });
  const bodyInput = editor.getByLabel(album ? 'Album description' : 'First post', { exact: true });
  await bodyInput.waitFor({ state: 'visible' });
  await page.waitForFunction(label => {
    const form = Array.from(document.querySelectorAll('form')).find(node => node.getAttribute('aria-label') === label);
    return form?.querySelector('textarea')?.disabled === false;
  }, editLabel, { timeout: 30000 });
  await titleInput.fill(title);
  await bodyInput.fill(body);
  const saved = mutationResponse(page, 'PUT', `/api/v1/discovery/native-objects/${statusId}`);
  const checkpoint = audit.streamCheckpoint();
  await editor.getByRole('button', { name: album ? 'Save album details' : 'Save discussion topic', exact: true }).click();
  const status = await responseJson(await saved);
  if (String(status.id) !== statusId || status.pleroma?.native?.fields?.title !== title) {
    throw new Error('Native edit did not return the same object with its revised title');
  }
  await audit.requireStreamUpdate(checkpoint, album ? 'edited album' : 'edited board topic');
  const task = album ? 'edit-photo-album' : 'edit-board-topic';
  await audit.directPass(task);
  audit.finish([task]);
  return { status };
}

async function replyToTopic(page, audit) {
  await openStatus(page, audit);
  await page.getByRole('button', { name: /^Reply$/ }).first().click();
  const dialog = page.getByRole('dialog').last();
  await dialog.waitFor({ state: 'visible', timeout: 30000 });
  const editor = dialog.locator('[contenteditable="true"]').first();
  await audit.requireVisibleControl('Discussion reply', editor);
  await audit.requireNaturalInstrument('board discussion', dialog);
  await editor.fill(body);
  const replied = mutationResponse(page, 'POST', '/api/v1/statuses');
  const checkpoint = audit.streamCheckpoint();
  await dialog.getByRole('button', { name: /^Post!?$/ }).last().click();
  const status = await responseJson(await replied);
  if (String(status.in_reply_to_id) !== statusId) throw new Error('Discussion reply lost its parent');
  await audit.requireStreamUpdate(checkpoint, 'board topic reply');
  await audit.directPass('reply-in-board-topic');
  audit.finish(['reply-in-board-topic']);
  return { status };
}

async function deleteObject(page, audit, album) {
  await openStatus(page, audit);
  await page.getByRole('button', { name: /^More$/ }).first().click();
  const remove = page.getByRole('menuitem', { name: /^Delete$/ }).first();
  await audit.requireVisibleControl('Delete native object', remove);
  await audit.requireNaturalInstrument(album ? 'album actions menu' : 'board topic actions menu', remove);
  const deleted = mutationResponse(page, 'DELETE', `/api/v1/statuses/${statusId}`);
  await remove.click();
  const confirm = page.getByRole('dialog').getByRole('button', { name: /^Delete$/ }).last();
  await confirm.waitFor({ state: 'visible', timeout: 30000 });
  await confirm.click();
  const response = await deleted;
  if (!response.ok()) throw new Error(`Native deletion returned HTTP ${response.status()}`);
  const task = album ? 'delete-photo-album' : 'delete-board-topic';
  await audit.directPass(task);
  audit.finish([task]);
  return { deletedId: statusId };
}

async function main() {
  requireEnvironment();
  const verified = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (!verified.ok) throw new Error(`QA credential lookup returned HTTP ${verified.status}`);
  const account = await verified.json();
  if (!account.id || !account.url) throw new Error('QA credentials did not identify a local user');
  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({ ignoreHTTPSErrors: true });
  const auth = {
    tokens: { [token]: { access_token: token, token_type: 'Bearer', scope: 'read write follow push', created_at: Math.floor(Date.now() / 1000), me: account.url } },
    users: { [account.url]: { id: String(account.id), url: account.url, access_token: token } },
    me: account.url,
  };
  await context.addInitScript(({ serialized, me }) => {
    localStorage.setItem('soapbox:auth', serialized);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serialized: JSON.stringify(auth), me: account.url });
  const page = await context.newPage();
  const badAccountRequests = [];
  const network = await context.newCDPSession(page);
  await network.send('Network.enable');
  network.on('Network.requestWillBeSent', event => {
    if (badAccountRequests.length < 5 && (event.request.url.includes('object%20Object') || event.request.url.includes('[object Object]'))) {
      // Retain the useful caller frames without dumping React's entire stack.
      badAccountRequests.push({ url: event.request.url, initiator: {
        type: event.initiator.type,
        callFrames: event.initiator.stack?.callFrames.slice(0,12),
      } });
    }
  });
  const audit = createNativeWorkflowAudit(page, 'smithereen');
  try {
    let result;
    if (action.endsWith('-create')) result = await createObject(page, audit, action.startsWith('album-'));
    else if (action.endsWith('-edit')) result = await editObject(page, audit, action.startsWith('album-'));
    else if (action === 'topic-reply') result = await replyToTopic(page, audit);
    else result = await deleteObject(page, audit, action.startsWith('album-'));
    process.stdout.write(JSON.stringify({ action, ...result }));
  } catch (error) {
    console.error(JSON.stringify({ action, error: String(error), badAccountRequests, url: page.url(), body: (await page.locator('body').innerText().catch(() => '')).slice(-8000) }));
    throw error;
  } finally {
    await browser.close();
  }
}

main().catch(error => {
  console.error(error.stack || error);
  process.exitCode = 1;
});

/* end of unfathomably-smithereen-workflow-browser.cjs */
