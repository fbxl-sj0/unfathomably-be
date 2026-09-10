/*
 * Project: Unfathomably federation smoke tests
 * ------------------------------------------------------------
 *
 * File: unfathomably-project-authoring-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Exercise local software-project authoring through the same visible
 *   workspace and issue controls an ordinary Unfathomably user receives.
 *
 * Responsibilities:
 *
 *   * authenticate the disposable browser with the smoke account
 *   * create a project through the project workspace editor
 *   * file an issue from the resulting project card
 *   * resolve and reopen the issue through its lifecycle control
 *   * prove the workflow creates only the intended project and issue records
 *   * report browser, HTTP, WebSocket, and direct-manipulation evidence
 *
 * This file intentionally does NOT contain:
 *
 *   * ForgeFed or ActivityPub document input
 *   * direct database or API-only creation shortcuts
 *   * claims that a stock Forgejo instance accepted the local objects
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.PROJECT_AUTHORING_TOKEN;
const action = process.env.PROJECT_AUTHORING_ACTION || 'author';
const existingProjectId = process.env.PROJECT_AUTHORING_PROJECT_ID;
const existingProjectTitle = process.env.PROJECT_AUTHORING_PROJECT_TITLE;
const existingIssueId = process.env.PROJECT_AUTHORING_ISSUE_ID;
const existingIssueTitle = process.env.PROJECT_AUTHORING_ISSUE_TITLE;

for (const [name, value] of Object.entries({
  NATIVE_WORKFLOW_SITE: site,
  PROJECT_AUTHORING_TOKEN: token,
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

const statusIds = async (accountId, headers) => {
  const response = await fetch(
    `${site}/api/v1/accounts/${encodeURIComponent(accountId)}/statuses?limit=40&exclude_replies=false`,
    { headers },
  );
  if (!response.ok) throw new Error(`Account status lookup returned ${response.status}`);

  return new Set((await response.json()).map(status => String(status.id)));
};

const deleteStatusThroughActions = async (page, audit, account, status) => {
  await page.goto(`${site}/@${account.acct}/posts/${status.id}`, {
    waitUntil: 'domcontentloaded',
    timeout: 60000,
  });
  await page.getByText(status.title, { exact: true }).first().waitFor({ timeout: 60000 });
  await audit.requireAuthenticatedStreamReady();

  const actions = page.getByRole('button', { name: 'More', exact: true }).first();
  await audit.requireVisibleControl(`${status.kind} actions`, actions);
  await audit.requireNaturalInstrument(`${status.kind} actions menu`, actions);
  await actions.click();

  const remove = page.getByRole('menuitem', { name: 'Delete', exact: true }).first();
  await audit.requireVisibleControl(`Delete ${status.kind}`, remove);
  await remove.click();

  const confirmation = page.getByRole('dialog').filter({
    has: page.getByRole('heading', { name: 'Delete post', exact: true }),
  });
  await confirmation.waitFor({ state: 'visible', timeout: 30000 });
  const responsePromise = page.waitForResponse(response => (
    response.request().method() === 'DELETE'
      && responsePath(response) === `/api/v1/statuses/${status.id}`
  ), { timeout: 30000 });
  const streamCheckpoint = audit.streamCheckpoint();
  await confirmation.getByRole('button', { name: 'Delete', exact: true }).click();
  const response = await responsePromise;
  if (!response.ok()) throw new Error(`Visible ${status.kind} deletion returned ${response.status()}`);
  await audit.requireStreamUpdate(streamCheckpoint, `deleted ${status.kind}`);

  const deleted = await fetch(`${site}/api/v1/statuses/${status.id}`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (deleted.status !== 404) {
    throw new Error(`Deleted ${status.kind} remained available with HTTP ${deleted.status}`);
  }
  await audit.directPass(status.task);
};

const main = async () => {
  const headers = { Authorization: `Bearer ${token}`, Accept: 'application/json' };
  const verifyResponse = await fetch(`${site}/api/v1/accounts/verify_credentials`, { headers });
  if (!verifyResponse.ok) throw new Error(`Credential verification returned ${verifyResponse.status}`);

  const account = await verifyResponse.json();
  if (!account.id || !account.url || !account.acct) {
    throw new Error('Credential response did not contain a complete account identity');
  }

  const beforeIds = await statusIds(account.id, headers);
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
  const audit = createNativeWorkflowAudit(page, 'forgefed');
  const browserErrors = [];
  const httpErrors = [];
  const serverErrors = [];
  const webSockets = [];

  page.on('pageerror', error => browserErrors.push(String(error)));
  page.on('console', (message) => {
    if (message.type() === 'error') browserErrors.push(message.text());
  });
  page.on('response', (response) => {
    if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
    if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
  });
  page.on('websocket', socket => webSockets.push(socket.url()));

  try {
    if (action === 'delete') {
      for (const [name, value] of Object.entries({
        PROJECT_AUTHORING_PROJECT_ID: existingProjectId,
        PROJECT_AUTHORING_PROJECT_TITLE: existingProjectTitle,
        PROJECT_AUTHORING_ISSUE_ID: existingIssueId,
        PROJECT_AUTHORING_ISSUE_TITLE: existingIssueTitle,
      })) {
        if (!value) throw new Error(`${name} is required for visible project cleanup`);
      }

      await deleteStatusThroughActions(page, audit, account, {
        id: existingIssueId,
        kind: 'issue',
        task: 'delete-local-project-issue',
        title: existingIssueTitle,
      });
      await deleteStatusThroughActions(page, audit, account, {
        id: existingProjectId,
        kind: 'project',
        task: 'delete-local-project',
        title: existingProjectTitle,
      });
      audit.finish(['delete-local-project-issue', 'delete-local-project']);
      process.stdout.write(JSON.stringify({
        browserErrors,
        deletedIssueId: existingIssueId,
        deletedProjectId: existingProjectId,
        httpErrors,
        serverErrors,
        webSockets,
      }));
      return;
    }

    const suffix = Date.now();
    const projectTitle = `Browser project ${suffix}`;
    const issueTitle = `Browser issue ${suffix}`;

    await page.goto(`${site}/worlds/development?create=1&template=software_project#worlds-create`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });

    const projectName = page.getByLabel('Project name');
    await projectName.waitFor({ state: 'visible', timeout: 60000 });
    const projectForm = projectName.locator('xpath=ancestor::form[1]');
    await audit.requireNaturalInstrument('project workspace editor', projectForm);
    await projectName.fill(projectTitle);
    await page.getByLabel('Project description').fill(
      'A browser-created project workspace with a tested issue lifecycle.',
    );
    await page.getByLabel('Software license').fill('AGPL-3.0-or-later');
    await page.getByLabel('Topics').fill('federation, testing');

    const projectResponsePromise = page.waitForResponse(
      response => response.request().method() === 'POST'
        && responsePath(response) === '/api/v1/discovery/native-objects',
      { timeout: 30000 },
    );
    const projectStreamCheckpoint = audit.streamCheckpoint();
    await page.getByRole('button', { name: 'Create project', exact: true }).last().click();
    const projectStatus = await responseJson(await projectResponsePromise);
    if (!projectStatus.id || !projectStatus.uri) {
      throw new Error('Creating the project did not return a status and canonical project identity');
    }
    await page.getByText('Published successfully.', { exact: false }).waitFor({ timeout: 30000 });
    await audit.requireStreamUpdate(projectStreamCheckpoint, 'created software project');
    await audit.directPass('create-local-project');

    const fileIssue = page.getByRole('link', { name: 'File its first issue', exact: true });
    await audit.requireVisibleControl('File an issue against the project', fileIssue);
    await fileIssue.click();

    const issueName = page.getByLabel('Issue title');
    await issueName.waitFor({ state: 'visible', timeout: 60000 });
    const issueForm = issueName.locator('xpath=ancestor::form[1]');
    await audit.requireNaturalInstrument('issue editor', issueForm);
    await issueName.fill(issueTitle);
    await page.getByLabel('Issue details').fill(
      'The issue must retain its project context and owner-controlled lifecycle.',
    );
    await page.getByLabel('Impact').selectOption('high');
    await page.getByLabel('Topics').fill('browser, workflow');

    const issueResponsePromise = page.waitForResponse(
      response => response.request().method() === 'POST'
        && responsePath(response) === '/api/v1/discovery/native-objects',
      { timeout: 30000 },
    );
    await page.getByRole('button', { name: 'Publish ticket', exact: true }).last().click();
    const issueStatus = await responseJson(await issueResponsePromise);
    if (!issueStatus.id || !issueStatus.uri) {
      throw new Error('Filing the issue did not return a status and canonical ticket identity');
    }
    await audit.directPass('file-local-project-issue');

    await page.goto(`${site}/@${account.acct}/posts/${issueStatus.id}`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    await page.getByText(issueTitle, { exact: true }).first().waitFor({ timeout: 60000 });

    const issueState = page.getByLabel('Change state');
    await issueState.waitFor({ state: 'visible', timeout: 60000 });
    const issueLifecycleControl = issueState.locator('..');
    await audit.requireNaturalInstrument('issue lifecycle control', issueLifecycleControl);
    await issueState.selectOption('resolved');
    const resolveResponsePromise = page.waitForResponse(
      response => response.request().method() === 'PATCH'
        && responsePath(response) === `/api/v1/discovery/native-objects/${issueStatus.id}/state`,
      { timeout: 30000 },
    );
    await page.getByRole('button', { name: 'Update state' }).click();
    const resolvedStatus = await responseJson(await resolveResponsePromise);
    if (resolvedStatus.pleroma?.native?.fields?.state !== 'resolved') {
      throw new Error('Resolving the issue did not return authoritative resolved state');
    }
    await audit.directPass('resolve-local-project-issue');

    await audit.requireNaturalInstrument('issue lifecycle control', issueLifecycleControl);
    await issueState.selectOption('open');
    const reopenResponsePromise = page.waitForResponse(
      response => response.request().method() === 'PATCH'
        && responsePath(response) === `/api/v1/discovery/native-objects/${issueStatus.id}/state`,
      { timeout: 30000 },
    );
    await page.getByRole('button', { name: 'Update state' }).click();
    const reopenedStatus = await responseJson(await reopenResponsePromise);
    if (reopenedStatus.pleroma?.native?.fields?.state !== 'open') {
      throw new Error('Reopening the issue did not return authoritative open state');
    }
    await audit.directPass('reopen-local-project-issue');

    const afterIds = await statusIds(account.id, headers);
    const newIds = [...afterIds].filter(id => !beforeIds.has(id));
    const expectedIds = new Set([String(projectStatus.id), String(issueStatus.id)]);
    if (newIds.length !== 2 || newIds.some(id => !expectedIds.has(id))) {
      throw new Error(`Project workflow created unexpected account statuses: ${newIds.join(', ')}`);
    }

    audit.finish([
      'create-local-project',
      'file-local-project-issue',
      'resolve-local-project-issue',
      'reopen-local-project-issue',
    ]);

    process.stdout.write(JSON.stringify({
      browserErrors,
      httpErrors,
      issueId: String(issueStatus.id),
      issueTitle,
      issueUri: issueStatus.uri,
      projectId: String(projectStatus.id),
      projectTitle,
      projectUri: projectStatus.uri,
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

/* end of unfathomably-project-authoring-workflow-browser.cjs */
