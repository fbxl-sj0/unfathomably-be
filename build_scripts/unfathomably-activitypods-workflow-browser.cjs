/*
 * Project: Unfathomably federation smoke tests
 * ------------------------------------------------------------
 *
 * File: unfathomably-activitypods-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Exercise a stock ActivityPods Project as an ordinary authenticated user
 *   through the current Unfathomably frontend.
 *
 * Responsibilities:
 *
 *   * authenticate the disposable browser with the smoke account
 *   * open the local presentation of the native Project
 *   * discuss the Project through visible post controls
 *   * create a local project and manage an issue through ordinary controls
 *   * report browser, HTTP, WebSocket, and direct-manipulation evidence
 *
 * This file intentionally does NOT contain:
 *
 *   * RDF, JSON-LD, ActivityPub, FEN, or protocol-form input
 *   * direct mutation of ActivityPods storage
 *   * claims that ActivityPods implements ForgeFed issue tracking
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.ACTIVITYPODS_BE_TOKEN;
const statusAcct = process.env.ACTIVITYPODS_STATUS_ACCT;
const statusId = process.env.ACTIVITYPODS_STATUS_ID;
const projectTitle = process.env.ACTIVITYPODS_PROJECT_TITLE;
const replyText = process.env.ACTIVITYPODS_REPLY_TEXT;

for (const [name, value] of Object.entries({
  NATIVE_WORKFLOW_SITE: site,
  ACTIVITYPODS_BE_TOKEN: token,
  ACTIVITYPODS_STATUS_ACCT: statusAcct,
  ACTIVITYPODS_STATUS_ID: statusId,
  ACTIVITYPODS_PROJECT_TITLE: projectTitle,
  ACTIVITYPODS_REPLY_TEXT: replyText,
})) {
  if (!value) throw new Error(`${name} is required`);
}

const responsePath = response => new URL(response.url()).pathname;

const responseJson = async (response) => {
  const contentType = response.headers()['content-type'] || '';
  if (!contentType.includes('json')) {
    throw new Error(`Expected JSON from ${response.url()}, received ${contentType || 'no content type'}`);
  }

  return response.json();
};

const main = async () => {
  const headers = { Authorization: `Bearer ${token}`, Accept: 'application/json' };
  const verifyResponse = await fetch(`${site}/api/v1/accounts/verify_credentials`, { headers });
  if (!verifyResponse.ok) throw new Error(`Credential verification returned ${verifyResponse.status}`);

  const account = await verifyResponse.json();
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
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, 'activitypods');
  const browserErrors = [];
  const httpErrors = [];
  const recoverableErrors = [];
  const serverErrors = [];
  const webSockets = [];
  let expectedConflictConsoleErrors = 0;

  page.on('pageerror', error => browserErrors.push(String(error)));
  page.on('console', (message) => {
    const expectedConflictMessage = expectedConflictConsoleErrors > 0
      && message.text() === 'Failed to load resource: the server responded with a status of 409 (Conflict)';

    if (message.type() === 'error' && expectedConflictMessage) {
      expectedConflictConsoleErrors -= 1;
    } else if (message.type() === 'error') {
      browserErrors.push(message.text());
    }
  });
  page.on('response', (response) => {
    if (response.status() === 409 && responsePath(response).endsWith('/state')) {
      recoverableErrors.push(`${response.status()} ${response.url()}`);
    } else if (response.status() >= 400) {
      httpErrors.push(`${response.status()} ${response.url()}`);
    }
    if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
  });
  page.on('websocket', socket => webSockets.push(socket.url()));

  try {
    // ActivityPods uses the PAIR vocabulary for a general coordination
    // Project. Discover that remote object in Coordination before moving to
    // Unfathomably's separate software-project and issue workflow below.
    await page.goto(`${site}/worlds/coordination`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });

    const discoveredTitle = page.getByText(projectTitle, { exact: true }).first();
    await discoveredTitle.waitFor({ timeout: 60000 });
    const localProject = discoveredTitle.locator(`xpath=self::a[contains(@href, "${statusId}")]`);
    await audit.requireVisibleControl('Open ActivityPods Project locally', localProject);
    audit.pass('discover-native-project');

    await localProject.click();
    await page.waitForURL(
      url => url.pathname === `/notice/${statusId}`,
      { timeout: 60000 },
    );
    await page.getByText(projectTitle, { exact: true }).first().waitFor({ timeout: 60000 });
    audit.pass('open-native-project');

    const protocolFields = page.locator(
      'input[aria-label*="RDF" i], input[aria-label*="JSON-LD" i], input[aria-label*="ActivityPub" i], textarea[aria-label*="RDF" i], textarea[aria-label*="JSON-LD" i], textarea[aria-label*="ActivityPub" i]',
    );
    await audit.requireAbsentPrimaryField('Linked-data protocol vocabulary', protocolFields);

    const reply = page.getByRole('button', { name: /^Respond$/ }).first();
    await reply.waitFor({ state: 'visible', timeout: 60000 });
    await audit.requireVisibleControl('Discuss ActivityPods Project', reply);
    await reply.click();

    const editor = page.getByRole('textbox').last();
    await audit.requireVisibleControl('Project discussion editor', editor);
    await audit.requireNaturalInstrument('project discussion', editor);
    await editor.click();
    await editor.pressSequentially(replyText);

    const publish = page.getByRole('button', { name: /^Post!?$/ }).last();
    await audit.requireVisibleControl('Publish Project discussion', publish);
    const replyResponsePromise = page.waitForResponse(
      response => response.request().method() === 'POST'
        && responsePath(response) === '/api/v1/statuses',
      { timeout: 30000 },
    );

    await publish.click();
    const replyResponse = await replyResponsePromise;
    if (!replyResponse.ok()) throw new Error(`Publishing the Project discussion returned HTTP ${replyResponse.status()}`);

    const replyStatus = await responseJson(replyResponse);
    if (!replyStatus.id || !replyStatus.uri || replyStatus.in_reply_to_id !== statusId) {
      throw new Error('Project discussion response did not retain its local parent');
    }

    await page.getByText(replyText, { exact: false }).first().waitFor({ timeout: 30000 });
    await audit.directPass('discuss-project-in-context');

    const workflowSuffix = Date.now();
    const localProjectTitle = `Browser project ${workflowSuffix}`;
    const localIssueTitle = `Browser issue ${workflowSuffix}`;

    await page.goto(`${site}/worlds/development?create=1&template=software_project#worlds-create`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    const projectName = page.getByLabel('Project name');
    await projectName.waitFor({ state: 'visible', timeout: 60000 });
    const projectForm = projectName.locator('xpath=ancestor::form[1]');
    await audit.requireNaturalInstrument('project workspace editor', projectForm);
    await projectName.fill(localProjectTitle);
    await page.getByLabel('Project description').fill('A browser-created project workspace with a tested issue lifecycle.');
    await page.getByLabel('Software license').fill('AGPL-3.0-or-later');
    await page.getByLabel('Topics').fill('federation, testing');

    const projectResponsePromise = page.waitForResponse(
      response => response.request().method() === 'POST'
        && responsePath(response) === '/api/v1/discovery/native-objects',
      { timeout: 30000 },
    );
    const projectStreamCheckpoint = audit.streamCheckpoint();
    await page.getByRole('button', { name: 'Create project', exact: true }).last().click();
    const localProjectStatus = await responseJson(await projectResponsePromise);
    if (!localProjectStatus.id || !localProjectStatus.uri) {
      throw new Error('Creating the local project did not return a status and canonical project identity');
    }
    await page.getByText('Published successfully.', { exact: false }).waitFor({ timeout: 30000 });
    await audit.requireStreamUpdate(projectStreamCheckpoint, 'created software project');
    await audit.directPass('create-local-project');

    const fileFirstIssue = page.getByRole('link', { name: 'File its first issue', exact: true });
    await fileFirstIssue.waitFor({ state: 'visible', timeout: 60000 });
    await audit.requireVisibleControl('File an issue against the local project', fileFirstIssue);

    const projectFeedPage = await context.newPage();
    projectFeedPage.on('pageerror', error => browserErrors.push(`project feed: ${String(error)}`));
    projectFeedPage.on('console', (message) => {
      if (message.type() === 'error') browserErrors.push(`project feed: ${message.text()}`);
    });
    projectFeedPage.on('response', (response) => {
      if (response.status() >= 400) httpErrors.push(`project feed: ${response.status()} ${response.url()}`);
      if (response.status() >= 500) serverErrors.push(`project feed: ${response.status()} ${response.url()}`);
    });

    await projectFeedPage.goto(`${site}/worlds/development`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    const localProjectHeading = projectFeedPage.getByText(localProjectTitle, { exact: true }).first();
    await localProjectHeading.waitFor({ timeout: 60000 });
    await projectFeedPage.close();
    await fileFirstIssue.click();

    const issueTitle = page.getByLabel('Issue title');
    await issueTitle.waitFor({ state: 'visible', timeout: 60000 });
    const issueForm = issueTitle.locator('xpath=ancestor::form[1]');
    await audit.requireNaturalInstrument('issue editor', issueForm);
    await issueTitle.fill(localIssueTitle);
    await page.getByLabel('Issue details').fill('The browser must prove that project issues retain context and have an owner-controlled lifecycle.');
    await page.getByLabel('Impact').selectOption('high');
    await page.getByLabel('Topics').fill('browser, workflow');

    const issueResponsePromise = page.waitForResponse(
      response => response.request().method() === 'POST'
        && responsePath(response) === '/api/v1/discovery/native-objects',
      { timeout: 30000 },
    );
    const submitIssue = issueForm.getByRole('button', { name: 'File issue', exact: true });
    await audit.requireVisibleControl('Submit project issue', submitIssue);
    await submitIssue.click();
    const localIssueStatus = await responseJson(await issueResponsePromise);
    if (!localIssueStatus.id || !localIssueStatus.uri) {
      throw new Error('Filing the local issue did not return a status and canonical ticket identity');
    }
    await audit.directPass('file-local-project-issue');

    await page.goto(`${site}/@${account.acct}/posts/${localIssueStatus.id}`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    await page.getByText(localIssueTitle, { exact: true }).first().waitFor({ timeout: 60000 });

    const issueState = page.getByLabel('Change state');
    await issueState.waitFor({ state: 'visible', timeout: 60000 });
    const issueLifecycleControl = issueState.locator('..');
    await audit.requireNaturalInstrument('issue lifecycle control', issueLifecycleControl);

    const issueRevision = localIssueStatus.pleroma?.native?.revision;
    if (!issueRevision) {
      throw new Error('The locally authored issue did not expose a lifecycle revision');
    }

    const statePath = `/api/v1/discovery/native-objects/${localIssueStatus.id}/state`;
    const concurrentPage = await context.newPage();
    concurrentPage.on('pageerror', error => browserErrors.push(`concurrent: ${String(error)}`));
    concurrentPage.on('console', (message) => {
      if (message.type() === 'error') browserErrors.push(`concurrent: ${message.text()}`);
    });
    concurrentPage.on('response', (response) => {
      if (response.status() >= 400) httpErrors.push(`concurrent: ${response.status()} ${response.url()}`);
      if (response.status() >= 500) serverErrors.push(`concurrent: ${response.status()} ${response.url()}`);
    });
    concurrentPage.on('websocket', socket => webSockets.push(socket.url()));
    await concurrentPage.goto(`${site}/@${account.acct}/posts/${localIssueStatus.id}`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    await concurrentPage.getByText(localIssueTitle, { exact: true }).first().waitFor({ timeout: 60000 });

    let releaseStaleRequest;
    let markStaleRequestHeld;
    let staleRequestWasHeld = false;
    const staleRequestHeld = new Promise(resolve => { markStaleRequestHeld = resolve; });
    const staleRequestRelease = new Promise(resolve => { releaseStaleRequest = resolve; });
    const staleRoute = `**${statePath}`;

    await page.route(staleRoute, async (route) => {
      if (!staleRequestWasHeld && route.request().method() === 'PATCH') {
        staleRequestWasHeld = true;
        markStaleRequestHeld();
        await staleRequestRelease;
      }

      await route.continue();
    });

    const conflictConsoleMessage = 'Failed to load resource: the server responded with a status of 409 (Conflict)';
    expectedConflictConsoleErrors = 1;
    audit.allowConsoleErrorOnce(conflictConsoleMessage);
    await issueState.selectOption('resolved');
    const staleResponsePromise = page.waitForResponse(
      response => response.request().method() === 'PATCH'
        && responsePath(response) === statePath,
      { timeout: 30000 },
    );
    await page.getByRole('button', { name: 'Update state' }).click();
    await staleRequestHeld;

    const concurrentState = concurrentPage.getByLabel('Change state');
    await concurrentState.selectOption('in_progress');
    const concurrentResponsePromise = concurrentPage.waitForResponse(
      response => response.request().method() === 'PATCH'
        && responsePath(response) === statePath,
      { timeout: 30000 },
    );
    await concurrentPage.getByRole('button', { name: 'Update state' }).click();
    const concurrentResponse = await concurrentResponsePromise;
    const concurrentStatus = await responseJson(concurrentResponse);
    if (concurrentResponse.status() !== 200
      || concurrentStatus.pleroma?.native?.fields?.state !== 'in_progress') {
      throw new Error('The simultaneous issue transition did not establish authoritative in-progress state');
    }

    releaseStaleRequest();
    const staleResponse = await staleResponsePromise;
    if (staleResponse.status() !== 409) {
      throw new Error(`The stale issue transition returned HTTP ${staleResponse.status()} instead of 409`);
    }

    await page.getByRole('alert').filter({ hasText: 'changed in another window' }).waitFor({ timeout: 30000 });
    if (await issueState.inputValue() !== 'in_progress') {
      throw new Error('The stale issue editor did not adopt the authoritative in-progress state');
    }
    await page.unroute(staleRoute);
    await concurrentPage.close();
    await audit.directPass('recover-from-simultaneous-issue-change');

    await issueState.selectOption('resolved');
    const resolveResponsePromise = page.waitForResponse(
      response => response.request().method() === 'PATCH'
        && responsePath(response) === statePath,
      { timeout: 30000 },
    );
    await page.getByRole('button', { name: 'Update state' }).click();
  const resolveResponse = await resolveResponsePromise;
  const resolvedStatus = await responseJson(resolveResponse);
    if (resolvedStatus.pleroma?.native?.fields?.state !== 'resolved') {
    const native = resolvedStatus.pleroma?.native;
    const responseError = resolvedStatus.error || '';
    const conflictState = resolvedStatus.current_state || '';
    const conflictRevision = resolvedStatus.current_updated_at || '';

    throw new Error(
      `Resolving the issue returned HTTP ${resolveResponse.status()} without authoritative resolved state ` +
      `(state=${String(native?.fields?.state)}, revision=${String(native?.revision)}, ` +
      `error=${String(responseError)}, current_state=${String(conflictState)}, ` +
      `current_updated_at=${String(conflictRevision)})`,
    );
    }
    await audit.directPass('resolve-local-project-issue');

    await audit.requireNaturalInstrument('issue lifecycle control', issueLifecycleControl);
    await issueState.selectOption('open');
    const reopenResponsePromise = page.waitForResponse(
      response => response.request().method() === 'PATCH'
        && responsePath(response) === `/api/v1/discovery/native-objects/${localIssueStatus.id}/state`,
      { timeout: 30000 },
    );
    await page.getByRole('button', { name: 'Update state' }).click();
    const reopenedStatus = await responseJson(await reopenResponsePromise);
    if (reopenedStatus.pleroma?.native?.fields?.state !== 'open') {
      throw new Error('Reopening the issue did not return authoritative open state');
    }
    await audit.directPass('reopen-local-project-issue');

    audit.finish([
      'discover-native-project',
      'open-native-project',
      'discuss-project-in-context',
      'create-local-project',
      'file-local-project-issue',
      'recover-from-simultaneous-issue-change',
      'resolve-local-project-issue',
      'reopen-local-project-issue',
    ]);

    process.stdout.write(JSON.stringify({
      browserErrors,
      httpErrors,
      issueId: String(localIssueStatus.id),
      issueUri: localIssueStatus.uri,
      projectId: String(localProjectStatus.id),
      projectUri: localProjectStatus.uri,
      recoverableErrors,
      replyId: String(replyStatus.id),
      replyUri: replyStatus.uri,
      serverErrors,
      webSockets,
    }));
  } finally {
    await browser.close();
  }
};

main().catch((error) => {
  console.error(error && error.stack ? error.stack : error);
  process.exit(1);
});

/* end of unfathomably-activitypods-workflow-browser.cjs */
