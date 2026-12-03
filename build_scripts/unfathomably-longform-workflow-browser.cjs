/*
 * Project: Unfathomably federation smoke tests
 * ------------------------------------------------------------
 *
 * File: unfathomably-longform-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Exercise long-form article authoring through the same visible editor an
 *   ordinary Unfathomably user receives.
 *
 * Responsibilities:
 *
 *   * authenticate the disposable browser with the smoke account
 *   * publish an article through the headline and article-body editor
 *   * prove that publishing creates exactly one native Article status
 *   * revise the article through the same visible long-form instrument
 *   * delete the article through its visible post actions
 *   * report browser, HTTP, WebSocket, and direct-manipulation evidence
 *
 * This file intentionally does NOT contain:
 *
 *   * ActivityPub JSON input
 *   * direct API-only article creation shortcuts
 *   * Ghost administration or database assertions
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.LONGFORM_WORKFLOW_TOKEN;
const action = process.env.LONGFORM_WORKFLOW_ACTION || 'author';
const existingArticleId = process.env.LONGFORM_WORKFLOW_ARTICLE_ID;
const existingArticleTitle = process.env.LONGFORM_WORKFLOW_ARTICLE_TITLE;
const editMarker = process.env.LONGFORM_WORKFLOW_EDIT_MARKER;

for (const [name, value] of Object.entries({
  NATIVE_WORKFLOW_SITE: site,
  LONGFORM_WORKFLOW_TOKEN: token,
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

const main = async () => {
  const headers = { Authorization: `Bearer ${token}`, Accept: 'application/json' };
  const verifyResponse = await fetch(`${site}/api/v1/accounts/verify_credentials`, { headers });
  if (!verifyResponse.ok) throw new Error(`Credential verification returned ${verifyResponse.status}`);

  const account = await verifyResponse.json();
  if (!account.id || !account.url || !account.acct) {
    throw new Error('Credential response did not contain a complete account identity');
  }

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
  const audit = createNativeWorkflowAudit(page, 'ghost');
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
    if (action === 'edit') {
      if (!existingArticleId || !existingArticleTitle || !editMarker) {
        throw new Error('Article id, title, and edit marker are required for visible long-form editing');
      }

      await page.goto(`${site}/@${account.acct}/posts/${existingArticleId}`, {
        waitUntil: 'domcontentloaded',
        timeout: 60000,
      });
      await page.getByText(existingArticleTitle, { exact: true }).first().waitFor({ timeout: 60000 });
      await audit.requireAuthenticatedStreamReady();

      const edit = page.locator(`button[data-native-edit-status-id="${existingArticleId}"]`).first();
      await audit.requireVisibleControl('Edit article', edit);
      const sourceResponsePromise = page.waitForResponse(response => (
        response.request().method() === 'GET'
          && responsePath(response) === `/api/v1/statuses/${existingArticleId}/source`
      ), { timeout: 30000 });
      await edit.click();

      const sourceResponse = await sourceResponsePromise;
      if (!sourceResponse.ok()) {
        throw new Error(`Visible article source loading returned ${sourceResponse.status()}`);
      }
      const sourcePayload = await responseJson(sourceResponse);
      if (typeof sourcePayload.text !== 'string' || !sourcePayload.text.trim()) {
        throw new Error('Visible article source loading returned an empty body');
      }

      const articleBody = page.getByLabel('Article body', { exact: true });
      const articleEditor = articleBody.locator('xpath=ancestor::form[1]');
      const articleError = page.getByRole('alert').filter({ hasText: 'Article' }).first();
      await page.waitForTimeout(1000);
      if (!(await articleBody.isVisible())) {
        const diagnostics = await page.evaluate((statusId) => ({
          alerts: Array.from(document.querySelectorAll('[role="alert"]')).map(element => element.textContent),
          buttons: Array.from(document.querySelectorAll('[data-native-edit-status-id]')).map(element => ({
            statusId: element.getAttribute('data-native-edit-status-id'),
            text: element.textContent,
          })),
          formCount: document.querySelectorAll('form').length,
          labels: Array.from(document.querySelectorAll('label')).map(element => element.textContent),
          statusId,
          textareaCount: document.querySelectorAll('textarea').length,
          url: location.href,
        }), existingArticleId);
        throw new Error(`Visible article editor did not render after source loading: ${JSON.stringify(diagnostics)}`);
      }
      const opened = await Promise.race([
        articleBody.waitFor({ state: 'visible', timeout: 30000 }).then(() => 'editor'),
        articleError.waitFor({ state: 'visible', timeout: 30000 }).then(() => 'error'),
      ]);
      if (opened === 'error') {
        throw new Error(`Visible article editing could not open: ${(await articleError.textContent()) || 'unknown error'}`);
      }
      await audit.requireNaturalInstrument('article editor', articleEditor);
      await articleBody.fill(`${editMarker}\n\nThis revision was saved through the visible article editor.`);

      const responsePromise = page.waitForResponse(response => (
        response.request().method() === 'PUT'
          && responsePath(response) === `/api/v1/discovery/native-objects/${existingArticleId}`
      ), { timeout: 30000 });
      const streamCheckpoint = audit.streamCheckpoint();
      await page.getByRole('button', { name: 'Save article', exact: true }).click();
      const updatedStatus = await responseJson(await responsePromise);
      if (String(updatedStatus.id) !== existingArticleId || updatedStatus.pleroma?.native?.type !== 'Article') {
        throw new Error('Visible article editing changed the status identity or native type');
      }
      await audit.requireStreamUpdate(streamCheckpoint, 'edited long-form article');

      const source = await fetch(`${site}/api/v1/statuses/${existingArticleId}/source`, { headers });
      if (!source.ok || !(await source.json()).text?.includes(editMarker)) {
        throw new Error('The saved article source did not contain the visible revision');
      }

      await audit.directPass('edit-long-form-article');
      audit.finish(['edit-long-form-article']);
      process.stdout.write(JSON.stringify({
        browserErrors,
        editedArticleId: existingArticleId,
        editMarker,
        httpErrors,
        serverErrors,
        webSockets,
      }));
      return;
    }

    if (action === 'delete') {
      if (!existingArticleId || !existingArticleTitle) {
        throw new Error('Article id and title are required for visible long-form cleanup');
      }

      await page.goto(`${site}/@${account.acct}/posts/${existingArticleId}`, {
        waitUntil: 'domcontentloaded',
        timeout: 60000,
      });
      await page.getByText(existingArticleTitle, { exact: true }).first().waitFor({ timeout: 60000 });
      await audit.requireAuthenticatedStreamReady();

      const actions = page.getByRole('button', { name: 'More', exact: true }).first();
      await audit.requireVisibleControl('Article actions', actions);
      await audit.requireNaturalInstrument('article actions menu', actions);
      await actions.click();

      const remove = page.getByRole('menuitem', { name: 'Delete', exact: true }).first();
      await audit.requireVisibleControl('Delete article', remove);
      await remove.click();

      const confirmation = page.getByRole('dialog').filter({
        has: page.getByRole('heading', { name: 'Delete post', exact: true }),
      });
      await confirmation.waitFor({ state: 'visible', timeout: 30000 });
      const responsePromise = page.waitForResponse(response => (
        response.request().method() === 'DELETE'
          && responsePath(response) === `/api/v1/statuses/${existingArticleId}`
      ), { timeout: 30000 });
      const streamCheckpoint = audit.streamCheckpoint();
      await confirmation.getByRole('button', { name: 'Delete', exact: true }).click();
      const response = await responsePromise;
      if (!response.ok()) throw new Error(`Visible article deletion returned ${response.status()}`);
      await audit.requireStreamUpdate(streamCheckpoint, 'deleted long-form article');

      const deleted = await fetch(`${site}/api/v1/statuses/${existingArticleId}`, { headers });
      if (deleted.status !== 404) {
        throw new Error(`Deleted article remained available with HTTP ${deleted.status}`);
      }

      await audit.directPass('delete-long-form-article');
      audit.finish(['delete-long-form-article']);
      process.stdout.write(JSON.stringify({
        browserErrors,
        deletedArticleId: existingArticleId,
        httpErrors,
        serverErrors,
        webSockets,
      }));
      return;
    }

    const beforeIds = await statusIds(account.id, headers);
    const suffix = Date.now();
    const articleTitle = `Browser long-form article ${suffix}`;
    const articleMarker = `BROWSER-GHOST-LONGFORM-${suffix}`;

    await page.goto(`${site}/worlds/longform?create=1&template=longform#worlds-create`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });

    const headline = page.getByLabel('Headline', { exact: true });
    await headline.waitFor({ state: 'visible', timeout: 60000 });
    const articleBody = page.getByRole('textbox', { name: 'Article', exact: true });
    const articleEditor = headline.locator('xpath=ancestor::form[1]');
    await audit.requireNaturalInstrument('article editor', articleEditor);
    await audit.requireVisibleControl('Article body', articleBody);
    await headline.fill(articleTitle);
    await articleBody.fill(
      `${articleMarker}\n\nThis article was written through the visible long-form editor, not a protocol form.`,
    );
    await page.getByLabel('Subtitle or deck').fill('A measured ordinary-reader publishing workflow');
    await page.getByLabel('Byline').fill('Alice');
    await page.getByLabel('Topics').fill('federation, long-form testing');

    await audit.requireAuthenticatedStreamReady();
    const responsePromise = page.waitForResponse(response => (
      response.request().method() === 'POST'
        && responsePath(response) === '/api/v1/discovery/native-objects'
    ), { timeout: 30000 });
    const streamCheckpoint = audit.streamCheckpoint();
    await page.getByRole('button', { name: 'Publish article', exact: true }).last().click();
    const articleStatus = await responseJson(await responsePromise);
    if (!articleStatus.id || !articleStatus.uri) {
      throw new Error('Publishing the article did not return a status and canonical article identity');
    }
    if (articleStatus.pleroma?.native?.type !== 'Article') {
      throw new Error('Published long-form object was flattened instead of remaining an Article');
    }
    await page.getByText('Published successfully.', { exact: false }).waitFor({ timeout: 30000 });
    await audit.requireStreamUpdate(streamCheckpoint, 'published long-form article');
    await audit.directPass('publish-long-form-article');

    const afterIds = await statusIds(account.id, headers);
    const newIds = [...afterIds].filter(id => !beforeIds.has(id));
    if (newIds.length !== 1 || newIds[0] !== String(articleStatus.id)) {
      throw new Error(`Long-form workflow created unexpected account statuses: ${newIds.join(', ')}`);
    }

    audit.finish(['publish-long-form-article']);
    process.stdout.write(JSON.stringify({
      articleId: String(articleStatus.id),
      articleMarker,
      articleTitle,
      articleUri: articleStatus.uri,
      browserErrors,
      httpErrors,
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

/* end of unfathomably-longform-workflow-browser.cjs */
