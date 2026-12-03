/*
 * Project: Unfathomably federation smoke tests
 * File: unfathomably-nodebb-workflow-browser.cjs
 * Purpose: Exercise a followed NodeBB category through the real frontend.
 * Responsibilities: use the visible composer, retain category/reply context,
 * require an authenticated WebSocket update and enforce the browser contract.
 * This file does not contain peer mutations, database assertions, transport
 * rewrites, certificate exceptions or production account automation.
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.NODEBB_WORKFLOW_TOKEN;
const action = process.env.NODEBB_WORKFLOW_ACTION;
const groupId = process.env.NODEBB_WORKFLOW_GROUP_ID;
const text = process.env.NODEBB_WORKFLOW_TEXT;
const parentId = process.env.NODEBB_WORKFLOW_PARENT_ID;
const parentAccount = process.env.NODEBB_WORKFLOW_PARENT_ACCOUNT;

function createNativeStatusObserver(page, accountId, timeoutMs = 60000) {
  const sockets = new Map();
  let waiting;

  const onSocket = socket => {
    const onFrame = frame => {
      if (!waiting) return;
      try {
        const raw = typeof frame.payload === 'string' ? frame.payload : Buffer.from(frame.payload).toString('utf8');
        if (Buffer.byteLength(raw) > 1_048_576) return;
        const envelope = JSON.parse(raw);
        if (envelope.event !== 'update') return;
        const status = typeof envelope.payload === 'string' ? JSON.parse(envelope.payload) : envelope.payload;
        if (!status || typeof status !== 'object' || !status.id || !status.uri
            || String(status.account?.id) !== accountId
            || String(status.group?.id) !== waiting.groupId
            || (status.in_reply_to_id == null ? null : String(status.in_reply_to_id)) !== waiting.parentId
            || !String(status.content || '').includes(waiting.text)) return;
        clearTimeout(waiting.timer);
        const resolve = waiting.resolve;
        waiting = undefined;
        resolve(status);
      } catch (_error) {
        // Unrelated frame formats are checked by the shared browser audit.
        // They cannot satisfy this action's exact author/group/parent binding.
      }
    };
    sockets.set(socket, onFrame);
    socket.on('framereceived', onFrame);
  };
  page.on('websocket', onSocket);

  return {
    wait(options) {
      if (waiting) throw new Error('A composer stream observation is already active');
      return new Promise((resolve, reject) => {
        const timer = setTimeout(() => {
          waiting = undefined;
          reject(new Error('The authored status did not arrive on its authenticated stream'));
        }, timeoutMs);
        waiting = { ...options, resolve, timer };
      });
    },
    dispose() {
      if (waiting) clearTimeout(waiting.timer);
      waiting = undefined;
      page.removeListener('websocket', onSocket);
      for (const [socket, listener] of sockets) socket.removeListener('framereceived', listener);
      sockets.clear();
    },
  };
}

async function readMutation(response, status) {
  if (!response.ok()) throw new Error(`Composer returned HTTP ${response.status()}`);
  const request = response.request();
  const contentType = request.headers()['content-type'] || '';
  let submitted;
  if (contentType.startsWith('application/json')) {
    submitted = JSON.parse(request.postData() || '{}');
  } else if (contentType.startsWith('application/x-www-form-urlencoded')) {
    submitted = Object.fromEntries(new URLSearchParams(request.postData() || ''));
  } else {
    throw new Error(`Unexpected composer request encoding: ${contentType}`);
  }
  if (!status.id || !status.uri || !String(status.content || '').includes(text)) {
    throw new Error('Composer stream lost the authored content or canonical identity');
  }
  if (!String(submitted.status || '').includes(text)) {
    throw new Error('Visible composer did not submit the authored content');
  }
  if (action === 'publish' && String(submitted.group_id) !== groupId) {
    throw new Error('Visible category composer did not address the followed category');
  }
  if (action === 'reply' && (String(submitted.in_reply_to_id) !== parentId
      || String(status.in_reply_to_id) !== parentId)) {
    throw new Error('Visible reply composer lost the canonical parent');
  }
  return status;
}

async function compose(page, audit, statusObserver) {
  if (action === 'publish') {
    await page.goto(`${site}/group/${groupId}`, { waitUntil: 'domcontentloaded' });
    // The avatar contributes "Avatar" to the accessible name. Match the
    // deliberate text suffix while retaining the actual button-role check.
    const open = page.getByRole('button', { name: /\bCompose to Group$/ });
    await audit.requireVisibleControl('Compose to followed NodeBB category', open);
    await open.click();
  } else {
    await page.goto(`${site}/@${parentAccount}/posts/${parentId}`, { waitUntil: 'domcontentloaded' });
    const open = page.getByRole('button', { name: /^Reply$/ }).first();
    await audit.requireVisibleControl('Reply to NodeBB topic', open);
    await open.click();
  }

  const dialog = page.getByRole('dialog').filter({ visible: true }).last();
  await dialog.waitFor({ state: 'visible' });
  const editor = dialog.getByRole('textbox').last();
  const instrument = action === 'publish' ? 'topic composer' : 'topic discussion';
  await audit.requireNaturalInstrument(instrument, dialog);
  await audit.requireVisibleControl('Write topic content', editor);
  await editor.fill(text);
  const publish = dialog.getByRole('button', { name: /^Post!?$/ }).last();
  await audit.requireVisibleControl('Publish category discussion', publish);
  await audit.requireAuthenticatedStreamReady();
  const checkpoint = audit.streamCheckpoint();
  const pending = page.waitForResponse(response => response.request().method() === 'POST'
    && new URL(response.url()).pathname === '/api/v1/statuses', { timeout: 60000 })
    .then(response => {
      if (!response.ok()) throw new Error(`Composer returned HTTP ${response.status()}`);
      return response;
    });
  // DevTools can discard response-body resources during a route transition.
  // Bind the real request to the full status delivered through the user stream,
  // then require that its content is visible. Never repeat the POST to read it.
  const streamed = statusObserver.wait({ groupId, parentId: action === 'reply' ? parentId : null, text });
  const [response, observed] = await Promise.all([pending, streamed, publish.click()]);
  const status = await readMutation(response, observed);
  await audit.requireStreamUpdate(checkpoint, 'NodeBB category discussion');
  await dialog.waitFor({ state: 'hidden' });
  await audit.requireVisibleControl('Authored category content', page.getByText(text, { exact: true }).first());
  const task = action === 'publish' ? 'publish-topic-in-followed-category' : 'reply-in-category-topic';
  await audit.directPass(task);
  audit.finish([task]);
  return status;
}

async function main() {
  if (!site || !token || !text || text.length > 1000 || !/^[A-Za-z0-9]+$/.test(groupId || '')
      || !['publish', 'reply'].includes(action)) {
    throw new Error('A site, disposable token, category identity, bounded text and supported action are required');
  }
  if (action === 'reply' && (!/^[A-Za-z0-9]+$/.test(parentId || '') || !parentAccount
      || /[/?#\s]/.test(parentAccount))) {
    throw new Error('Reply workflow requires a canonical parent and account route');
  }
  const verification = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (!verification.ok) throw new Error(`Disposable credential check returned HTTP ${verification.status}`);
  const account = await verification.json();
  if (!account.id || !account.url) throw new Error('Disposable account identity is missing');
  const auth = {
    tokens: { [token]: { access_token: token, token_type: 'Bearer', scope: 'read write follow push',
      created_at: Math.floor(Date.now() / 1000), me: account.url } },
    users: { [account.url]: { id: String(account.id), url: account.url, access_token: token } },
    me: account.url,
  };

  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({ ignoreHTTPSErrors: false });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });
  const page = await context.newPage();
  page.setDefaultTimeout(30000);
  const statusObserver = createNativeStatusObserver(page, String(account.id));
  const audit = createNativeWorkflowAudit(page, 'nodebb');
  try {
    const status = await compose(page, audit, statusObserver);
    process.stdout.write(JSON.stringify({ action, status }));
  } catch (error) {
    console.error(JSON.stringify({ error: String(error), url: page.url(),
      body: (await page.locator('body').innerText().catch(() => '')).slice(0, 5000) }));
    process.exitCode = 1;
  } finally {
    statusObserver.dispose();
    await browser.close();
  }
}

main().catch(error => {
  console.error(error);
  process.exitCode = 1;
});

/* end of unfathomably-nodebb-workflow-browser.cjs */
