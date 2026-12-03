/*
 * Unfathomably coordination browser workflow
 * -------------------------------------------
 *
 * File: unfathomably-coordination-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Exercise an offer or request through an ordinary-user coordination path.
 *
 * Responsibilities:
 *
 *   - create an offer or request through the plain-language Worlds editor
 *   - discover a record by its human title
 *   - require plain offer/request language in the primary interface
 *   - save the record without publishing another status
 *   - start a contextual discussion and return the created reply identity
 *   - advance an authored item through visible coordination lifecycle controls
 *   - prove stale-change recovery and concurrent browser-tab transitions
 *   - delete an authored item through the visible status actions menu
 *   - reject browser, request, and backend errors
 *
 * This file intentionally does NOT contain:
 *
 *   - stock ActivityPods or Mutual Aid assertions
 *   - direct API mutations for save or reply actions
 *   - protocol identifiers as ordinary-user input
 */

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.COORDINATION_TOKEN;
const platform = process.env.COORDINATION_PLATFORM || 'mutual-aid';
const action = process.env.COORDINATION_ACTION || 'interact';
const statusId = process.env.COORDINATION_STATUS_ID;
const title = process.env.COORDINATION_TITLE;
// Catalogue labels may be generated after search. A summary-only peer
// object needs its indexed, authored text for the query.
const searchQuery = process.env.COORDINATION_SEARCH_QUERY || title;
const summaryOnlyRecord = Boolean(process.env.COORDINATION_SEARCH_QUERY);
const summaryText = process.env.COORDINATION_SUMMARY_TEXT;
const role = process.env.COORDINATION_ROLE;
const saveLabel = process.env.COORDINATION_SAVE_LABEL;
const actionLabel = process.env.COORDINATION_ACTION_LABEL;
const replyText = process.env.COORDINATION_REPLY_TEXT;
const statusAcct = process.env.COORDINATION_STATUS_ACCT;
const transitionActionLabel = process.env.COORDINATION_TRANSITION_ACTION_LABEL;
const transitionState = process.env.COORDINATION_TRANSITION_STATE;
const transitionStateLabel = process.env.COORDINATION_TRANSITION_STATE_LABEL;
const initialState = process.env.COORDINATION_INITIAL_STATE;
const initialStateLabel = process.env.COORDINATION_INITIAL_STATE_LABEL;
const proveAdverseTransition = process.env.COORDINATION_PROVE_ADVERSE_TRANSITION === '1';
const proveConcurrentTransition = process.env.COORDINATION_PROVE_CONCURRENT_TRANSITION === '1';
const commitmentLabel = process.env.COORDINATION_COMMITMENT_LABEL;
const commitmentNote = process.env.COORDINATION_COMMITMENT_NOTE;
const commitmentSubmitLabel = process.env.COORDINATION_COMMITMENT_SUBMIT_LABEL;

const asJson = async (response) => {
  const text = await response.text();

  try {
    return JSON.parse(text);
  } catch (_error) {
    throw new Error(`Expected JSON from ${response.url()}, received ${text.slice(0, 200)}`);
  }
};

const responsePath = (response) => new URL(response.url()).pathname;

// Hydrated discovery items use the normal post renderer. Their catalogue
// article is intentionally collapsed, so it is not the primary result.
const coordinationSearchResult = (page, id, text) => page
  .locator('#worlds-search [data-testid="status"]')
  .filter({ has: page.locator(`[data-id=${JSON.stringify(String(id))}]`), hasText: text || undefined })
  .first();

const openCoordinationDetails = async (card, audit) => {
  // A submitted search replaces its previous results. Do not treat a result
  // that has not arrived yet as an article with no disclosure controls.
  await card.waitFor({ state: 'attached', timeout: 90000 });
  const details = card.locator('xpath=ancestor::details[1]');
  if (await details.count() && !await details.evaluate(element => element.open)) {
    const summary = details.locator(':scope > summary');
    await audit.requireVisibleControl('Offer and request details', summary);
    await summary.click();
  }
};

const participantConfirmation = (label) => {
  if (label === 'I can help') return 'Private help offer created.';
  if (label === 'Request this') return 'Private request created.';
  return 'Private response created.';
};

const requirePrivateResponse = (status) => {
  if (!status?.id || !status.uri || status.visibility !== 'direct') {
    throw new Error('The coordination response was not returned as a direct status');
  }
  return status;
};

const conversationTarget = (href, currentUrl) => {
  if (!href) throw new Error('The private conversation link has no destination');
  const current = new URL(currentUrl);
  const target = new URL(href, current);
  if (target.origin !== current.origin || target.href === current.href) {
    throw new Error('The private conversation link did not select a new local conversation');
  }
  return target.href;
};

const fetchAuthoredStatusIds = async (accountId) => {
  const response = await fetch(
    `${site}/api/v1/accounts/${encodeURIComponent(String(accountId))}/statuses?exclude_reblogs=true&limit=80`,
    { headers: { authorization: `Bearer ${token}` } },
  );

  if (!response.ok) {
    throw new Error(`Authored status lookup returned ${response.status}`);
  }

  const statuses = await asJson(response);

  if (!Array.isArray(statuses)) {
    throw new Error('Authored status lookup did not return a status list');
  }

  return new Set(statuses.map((status) => String(status.id)));
};

const requireOnlyNewStatus = (before, after, expectedId, message) => {
  const added = [...after].filter((id) => !before.has(id));
  const removed = [...before].filter((id) => !after.has(id));

  if (added.length !== 1 || added[0] !== String(expectedId) || removed.length !== 0) {
    throw new Error(message);
  }
};

const requireUnchangedStatusIds = (before, after, message) => {
  const added = [...after].filter((id) => !before.has(id));
  const removed = [...before].filter((id) => !after.has(id));

  if (added.length !== 0 || removed.length !== 0) {
    throw new Error(message);
  }
};

const main = async () => {
  if (!site || !token || !title || !['commit', 'create', 'delete', 'interact', 'transition'].includes(action)) {
    throw new Error('Coordination browser workflow environment is incomplete');
  }

  if (action === 'interact' && (!statusId || !summaryText || !role || !saveLabel || !actionLabel || !replyText)) {
    throw new Error('Coordination interaction workflow environment is incomplete');
  }

  if (action === 'transition' && (
    !statusId || !statusAcct || !transitionActionLabel || !transitionState || !transitionStateLabel
  )) {
    throw new Error('Coordination lifecycle workflow environment is incomplete');
  }

  if (action === 'transition' && proveAdverseTransition && (!initialState || !initialStateLabel)) {
    throw new Error('Coordination adverse lifecycle workflow environment is incomplete');
  }

  if (action === 'commit' && (
    !statusId || !statusAcct || !commitmentLabel || !commitmentNote || !commitmentSubmitLabel
  )) {
    throw new Error('Coordination participant workflow environment is incomplete');
  }

  const verifyResponse = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  });
  if (!verifyResponse.ok) throw new Error(`Credential verification returned ${verifyResponse.status}`);
  const account = await verifyResponse.json();
  const authoredStatusIdsBefore = await fetchAuthoredStatusIds(account.id);
  const authToken = {
    access_token: token,
    token_type: 'Bearer',
    scope: 'read write follow push admin',
    created_at: Math.floor(Date.now() / 1000),
    me: account.url,
  };
  const auth = {
    tokens: { [token]: authToken },
    users: { [account.url]: { id: String(account.id), url: account.url, access_token: token } },
    me: account.url,
  };

  const browser = await chromium.launch({ headless: true });
  const context = await browser.newContext({ ignoreHTTPSErrors: true });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, platform);
  const browserErrors = [];
  const expectedHttpErrors = [];
  const httpErrors = [];
  const serverErrors = [];
  const webSockets = [];

  const observePage = (observedPage) => {
    observedPage.on('console', (message) => {
      const text = message.text();
      const expectedConflictConsole = proveAdverseTransition
        && action === 'transition'
        && message.type() === 'error'
        && text.includes('Failed to load resource')
        && text.includes('409');

      if (message.type() === 'error' && !expectedConflictConsole) browserErrors.push(text);
    });
    observedPage.on('pageerror', (error) => browserErrors.push(String(error)));
    observedPage.on('response', (response) => {
      const expectedTransitionFailure = proveAdverseTransition
        && action === 'transition'
        && response.status() === 409
        && responsePath(response) === `/api/v1/discovery/native-objects/${statusId}/state`;

      if (expectedTransitionFailure) {
        expectedHttpErrors.push(`${response.status()} ${response.url()}`);
        return;
      }

      if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
      if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
    });
    observedPage.on('websocket', (socket) => {
      webSockets.push(socket.url());
      socket.on('socketerror', (error) => browserErrors.push(`WebSocket ${socket.url()}: ${error}`));
    });
  };

  observePage(page);

  try {
    if (action === 'create') {
      await page.goto(`${site}/worlds/coordination?view=create`, { waitUntil: 'domcontentloaded', timeout: 60000 });
      const titleInput = page.getByPlaceholder('What are you offering or looking for?');
      await audit.requireVisibleControl('Offer or request title', titleInput);
      const editor = titleInput.locator('xpath=ancestor::form[1]');
      await audit.requireNaturalInstrument('coordination editor', editor);

      const offer = page.getByRole('button', { name: 'I can help', exact: true });
      const transfer = page.getByRole('button', { name: 'Give something', exact: true });
      await audit.requireVisibleControl('I can help', offer);
      await offer.click();
      await audit.requireVisibleControl('Give something', transfer);
      await transfer.click();

      const resource = page.getByPlaceholder('Translation, transport, meeting space...');
      const details = page.getByPlaceholder('Explain what you are offering or requesting, any constraints, and how someone should respond.');
      await audit.requireVisibleControl('Offered resource', resource);
      await audit.requireVisibleControl('Coordination details', details);
      await titleInput.fill(title);
      await resource.fill('A cordless drill available to borrow');
      await details.fill('Available for a short local loan. Reply here to arrange a public handoff location.');

      const publish = page.getByRole('button', { name: 'Publish coordination item', exact: true });
      await audit.requireVisibleControl('Publish coordination item', publish);
      const createResponsePromise = page.waitForResponse(
        response => response.request().method() === 'POST'
          && responsePath(response) === '/api/v1/discovery/native-objects',
        { timeout: 30000 },
      );
      const streamCheckpoint = audit.streamCheckpoint();
      await publish.click();
      const createResponse = await createResponsePromise;
      const createdStatus = await asJson(createResponse);
      if (!createResponse.ok()) {
        throw new Error(
          `Publishing the coordination item returned HTTP ${createResponse.status()}: ${JSON.stringify(createdStatus)}`,
        );
      }
      if (!createdStatus.id || !createdStatus.uri) {
        throw new Error('Published coordination item omitted its status identity');
      }

      const authoredStatusIdsAfterCreate = await fetchAuthoredStatusIds(account.id);
      requireOnlyNewStatus(
        authoredStatusIdsBefore,
        authoredStatusIdsAfterCreate,
        createdStatus.id,
        'Publishing one coordination item did not create exactly one status',
      );

      await page.getByText('Published successfully. Its native actions are available on the item.', { exact: true })
        .waitFor({ timeout: 30000 });
      await audit.requireStreamUpdate(streamCheckpoint, 'published coordination item');
      await audit.directPass('create-offer-with-plain-language-editor');
      audit.finish(['create-offer-with-plain-language-editor']);
      await page.waitForTimeout(1000);
      process.stdout.write(JSON.stringify({
        action,
        browserErrors,
        createdId: String(createdStatus.id),
        createdUri: createdStatus.uri,
        httpErrors,
        serverErrors,
        statusCountBefore: authoredStatusIdsBefore.size,
        webSockets,
      }));
      return;
    }

    if (action === 'commit') {
      await page.goto(`${site}/@${statusAcct}/posts/${statusId}`, {
        waitUntil: 'domcontentloaded',
        timeout: 60000,
      });
      await page.getByText(title, { exact: true }).first().waitFor({ timeout: 60000 });

      // Imported Proposals can carry a content warning. Use the same
      // visible reveal button as a participant before testing their action.
      const showContent = page.getByTestId('sensitive-overlay')
        .getByRole('button', { name: 'Show Content', exact: true });
      if (await showContent.isVisible()) {
        await showContent.click();
        await showContent.waitFor({ state: 'hidden' });
      }

      const participantAction = page.getByRole('button', { name: commitmentLabel, exact: true });
      await audit.requireVisibleControl(commitmentLabel, participantAction);
      await audit.requireNaturalInstrument('coordination participant action', participantAction);
      await participantAction.click();

      const note = page.getByLabel('Optional note');
      await audit.requireVisibleControl('Optional note', note);
      await note.fill(commitmentNote);

      const createResponsePromise = page.waitForResponse(
        response => response.request().method() === 'POST'
          && responsePath(response) === '/api/v1/discovery/native-objects',
        { timeout: 30000 },
      );
      const streamCheckpoint = audit.streamCheckpoint();
      await page.getByRole('button', { name: commitmentSubmitLabel, exact: true }).click();
      const createResponse = await createResponsePromise;
      if (!createResponse.ok()) {
        throw new Error(`Sending the coordination response returned HTTP ${createResponse.status()}`);
      }

      const createdStatus = requirePrivateResponse(await asJson(createResponse));

      const successText = participantConfirmation(commitmentLabel);
      await page.getByText(successText, { exact: true }).waitFor({ timeout: 30000 });
      const conversation = page.getByRole('link', { name: 'View conversation', exact: true });
      await audit.requireVisibleControl('Open the private coordination conversation', conversation);
      const target = conversationTarget(await conversation.getAttribute('href'), page.url());
      await audit.requireStreamUpdate(streamCheckpoint, 'private coordination response');

      const authoredStatusIdsAfterCommitment = await fetchAuthoredStatusIds(account.id);
      requireOnlyNewStatus(
        authoredStatusIdsBefore,
        authoredStatusIdsAfterCommitment,
        createdStatus.id,
        'Sending one coordination response did not create exactly one status',
      );

      const publicTimeline = await asJson(await fetch(`${site}/api/v1/timelines/public?local=true&limit=40`, {
        headers: { authorization: `Bearer ${token}` },
      }));
      if (Array.isArray(publicTimeline) && publicTimeline.some(item => String(item.id) === String(createdStatus.id))) {
        throw new Error('The private coordination response leaked into the public timeline');
      }

      await Promise.all([
        page.waitForURL(target, { timeout: 30000 }),
        conversation.click(),
      ]);
      await page.getByText(commitmentNote, { exact: false }).first().waitFor({ timeout: 30000 });
      await audit.directPass('respond-to-coordination-item-with-natural-action');
      audit.finish(['respond-to-coordination-item-with-natural-action']);
      process.stdout.write(JSON.stringify({
        action,
        browserErrors,
        commitmentId: String(createdStatus.id),
        commitmentUri: createdStatus.uri,
        httpErrors,
        serverErrors,
        webSockets,
      }));
      return;
    }

    if (action === 'delete') {
      if (!statusId || !statusAcct) throw new Error('Coordination deletion workflow environment is incomplete');

      await page.goto(`${site}/@${statusAcct}/posts/${statusId}`, {
        waitUntil: 'domcontentloaded',
        timeout: 60000,
      });
      await page.getByText(title, { exact: false }).first().waitFor({ timeout: 60000 });
      const actions = page.getByRole('button', { name: 'More', exact: true }).first();
      await audit.requireVisibleControl('More coordination actions', actions);
      await audit.requireNaturalInstrument('coordination actions menu', actions);
      await actions.click();
      const deleteItem = page.getByRole('menuitem', { name: 'Delete', exact: true }).first();
      await audit.requireVisibleControl('Delete coordination item', deleteItem);
      await deleteItem.click();

      const confirmation = page.getByRole('dialog').filter({ hasText: /Delete post/ }).first();
      await confirmation.waitFor({ timeout: 30000 });
      const confirmDelete = confirmation.getByRole('button', { name: 'Delete', exact: true });
      await audit.requireVisibleControl('Confirm coordination item deletion', confirmDelete);
      const deleteResponsePromise = page.waitForResponse(
        response => response.request().method() === 'DELETE'
          && responsePath(response) === `/api/v1/statuses/${statusId}`,
        { timeout: 30000 },
      );
      const streamCheckpoint = audit.streamCheckpoint();
      await confirmDelete.click();
      const deleteResponse = await deleteResponsePromise;
      if (!deleteResponse.ok()) {
        throw new Error(`Deleting the coordination item returned HTTP ${deleteResponse.status()}`);
      }
      await audit.requireStreamUpdate(streamCheckpoint, 'deleted coordination item');

      const deletedStatus = await fetch(`${site}/api/v1/statuses/${statusId}`, {
        headers: { authorization: `Bearer ${token}` },
      });
      if (deletedStatus.status !== 404) {
        throw new Error(`Deleted coordination item remained available with HTTP ${deletedStatus.status}`);
      }

      await audit.directPass('delete-coordination-item');
      audit.finish(['delete-coordination-item']);
      process.stdout.write(JSON.stringify({
        action,
        browserErrors,
        deletedId: statusId,
        expectedHttpErrors,
        httpErrors,
        serverErrors,
        webSockets,
      }));
      return;
    }

    if (action === 'transition') {
      await page.goto(`${site}/@${statusAcct}/posts/${statusId}`, {
        waitUntil: 'domcontentloaded',
        timeout: 60000,
      });
      await page.getByText(title, { exact: false }).first().waitFor({ timeout: 30000 });
      const transition = page.getByRole('button', { name: transitionActionLabel, exact: true });
      await audit.requireVisibleControl(transitionActionLabel, transition);
      await audit.requireNaturalInstrument(
        'coordination lifecycle controls',
        transition.locator('xpath=ancestor::div[@aria-label="Coordination lifecycle controls"]'),
      );

      if (proveAdverseTransition) {
        const expectedMessage = 'This item changed elsewhere. Review the latest state and try again.';
        const routePattern = `**/api/v1/discovery/native-objects/${statusId}/state`;
        const rejectStaleTransition = route => route.fulfill({
          body: JSON.stringify({
            current_state: initialState,
            current_updated_at: null,
            error: expectedMessage,
          }),
          contentType: 'application/json',
          status: 409,
        });
        await page.route(routePattern, rejectStaleTransition);
        const rejectedResponsePromise = page.waitForResponse(
          response => response.request().method() === 'PATCH'
            && response.status() === 409
            && responsePath(response) === `/api/v1/discovery/native-objects/${statusId}/state`,
          { timeout: 30000 },
        );
        audit.allowConsoleErrorOnce(
          'Failed to load resource: the server responded with a status of 409 (Conflict)',
        );
        await transition.click();
        await rejectedResponsePromise;
        await page.getByText(expectedMessage, { exact: true }).waitFor({ timeout: 30000 });
        await page.getByText(initialStateLabel, { exact: true }).first().waitFor({ timeout: 30000 });
        await page.unroute(routePattern, rejectStaleTransition);
        await transition.waitFor({ state: 'visible', timeout: 30000 });

        if (await transition.isDisabled()) {
          throw new Error('Coordination lifecycle control remained disabled after a recoverable conflict');
        }
      }

      const transitionPages = [{ audit, page, transition }];

      if (proveConcurrentTransition) {
        const concurrentPage = await context.newPage();
        observePage(concurrentPage);
        const concurrentAudit = createNativeWorkflowAudit(concurrentPage, platform);
        await concurrentPage.goto(`${site}/@${statusAcct}/posts/${statusId}`, {
          waitUntil: 'domcontentloaded',
          timeout: 60000,
        });
        await concurrentPage.getByText(title, { exact: false }).first().waitFor({ timeout: 30000 });
        const concurrentControl = concurrentPage.getByRole('button', {
          name: transitionActionLabel,
          exact: true,
        });
        await concurrentAudit.requireVisibleControl(transitionActionLabel, concurrentControl);
        await concurrentAudit.requireNaturalInstrument(
          'coordination lifecycle controls',
          concurrentControl.locator('xpath=ancestor::div[@aria-label="Coordination lifecycle controls"]'),
        );
        transitionPages.push({ audit: concurrentAudit, page: concurrentPage, transition: concurrentControl });
      }

      const responsePromises = transitionPages.map(({ page: transitionPage }) => transitionPage.waitForResponse(
        response => response.request().method() === 'PATCH'
          && responsePath(response) === `/api/v1/discovery/native-objects/${statusId}/state`,
        { timeout: 30000 },
      ));
      const streamCheckpoints = transitionPages.map(({ audit: transitionAudit }) => transitionAudit.streamCheckpoint());
      await Promise.all(transitionPages.map(({ transition: transitionControl }) => transitionControl.click()));
      const responses = await Promise.all(responsePromises);
      const transitionedStatuses = [];

      for (const response of responses) {
        if (!response.ok()) throw new Error(`Changing coordination state returned HTTP ${response.status()}`);
        const transitionedStatus = await asJson(response);
        if (String(transitionedStatus.id) !== statusId || !JSON.stringify(transitionedStatus).includes(transitionState)) {
          throw new Error('Coordination lifecycle response omitted the requested state');
        }
        transitionedStatuses.push(response.status());
      }

      await Promise.all(transitionPages.map(({ audit: transitionAudit }, index) => (
        transitionAudit.requireStreamUpdate(streamCheckpoints[index], 'coordination lifecycle transition')
      )));
      await Promise.all(transitionPages.map(({ page: transitionPage }) => (
        transitionPage.getByText(transitionStateLabel, { exact: true }).first().waitFor({ timeout: 30000 })
      )));
      const authoredStatusIdsAfterTransition = await fetchAuthoredStatusIds(account.id);
      requireUnchangedStatusIds(
        authoredStatusIdsBefore,
        authoredStatusIdsAfterTransition,
        'Changing coordination state unexpectedly changed authored statuses',
      );

      if (proveAdverseTransition && expectedHttpErrors.length !== 1) {
        throw new Error('The lifecycle workflow did not observe exactly one recoverable conflict');
      }

      for (const { page: transitionPage } of transitionPages.slice(1)) {
        await transitionPage.close();
      }

      await audit.directPass('manage-coordination-lifecycle');
      audit.finish(['manage-coordination-lifecycle']);
      process.stdout.write(JSON.stringify({
        action,
        browserErrors,
        concurrentStatuses: transitionedStatuses,
        expectedHttpErrors,
        httpErrors,
        serverErrors,
        state: transitionState,
        statusId,
        webSockets,
      }));
      return;
    }

    await page.goto(`${site}/worlds/coordination?view=search`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    const primarySearch = page.getByLabel('Search this world');
    await audit.requireVisibleControl('Search this world', primarySearch);
    await primarySearch.fill(searchQuery);
    const primarySearchForm = primarySearch.locator('xpath=ancestor::form[1]');
    const primarySubmit = primarySearchForm.getByRole('button', { name: 'Search', exact: true });
    await audit.requireVisibleControl('Search this world', primarySubmit);
    await primarySubmit.click();

    const primaryCard = coordinationSearchResult(page, statusId, summaryOnlyRecord ? undefined : title);
    await primaryCard.waitFor({ timeout: 90000 });
    const renderedHeading = summaryOnlyRecord ? summaryText : title;
    await primaryCard.getByText(renderedHeading, { exact: true }).first().waitFor({ timeout: 30000 });
    const localHandoff = primaryCard.locator('[role="link"]').first();
    await audit.requireVisibleControl('Open coordination result locally', localHandoff);
    audit.pass('discover-offer-or-request');

    const moreWays = page.getByText('More ways to find things', { exact: true });
    await audit.requireVisibleControl('More coordination search tools', moreWays);
    await moreWays.click();
    const search = page.getByLabel('Search coordination records');
    await audit.requireVisibleControl('Search offers and requests', search);
    const coordinationPanel = search.locator('xpath=ancestor::section[1]');
    await search.fill(searchQuery);
    const submit = page.getByRole('button', { name: 'Search local records' });
    await audit.requireVisibleControl('Search offers and requests', submit);
    const localSearchResponsePromise = page.waitForResponse((response) => {
      const url = new URL(response.url());
      return response.request().method() === 'GET'
        && url.pathname === '/api/v1/discovery/native'
        && url.searchParams.get('family') === 'coordination'
        && url.searchParams.get('q') === searchQuery;
    }, { timeout: 60000 });
    await submit.click();
    const localSearchResponse = await localSearchResponsePromise;
    if (!localSearchResponse.ok()) {
      throw new Error(`Searching coordination records returned HTTP ${localSearchResponse.status()}`);
    }
    const localSearchFailure = await localSearchResponse.finished();
    if (localSearchFailure) throw localSearchFailure;

    const card = coordinationPanel.locator('article').filter({ hasText: title }).filter({ hasText: summaryText }).first();
    await openCoordinationDetails(card, audit);
    await card.waitFor({ timeout: 90000 });
    await card.getByText(title, { exact: true }).first().waitFor({ timeout: 30000 });
    await card.getByText(summaryText, { exact: false }).first().waitFor({ timeout: 30000 });
    await card.getByText(role, { exact: true }).first().waitFor({ timeout: 30000 });
    // A source hostname such as bonfire-valueflows-ref.example.com is
    // provenance. Match protocol vocabulary as standalone display text.
    const protocolJargon = card.getByText(/(?<![\w.-])ValueFlows(?![\w.-])|ActivityPub URL|actor URI/i);
    const jargonCount = await protocolJargon.count();

    for (let index = 0; index < jargonCount; index += 1) {
      if (await protocolJargon.nth(index).isVisible()) {
        throw new Error('The primary coordination workflow exposes protocol vocabulary');
      }
    }

    audit.pass('understand-coordination-in-plain-language');

    const save = card.getByRole('button', { name: saveLabel });
    await audit.requireVisibleControl(saveLabel, save);
    await audit.requireNaturalInstrument('coordination tracker', save);
    const saveResponsePromise = page.waitForResponse(
      response => response.request().method() === 'PUT'
        && responsePath(response) === '/api/v1/discovery/native-objects/state',
      { timeout: 30000 },
    );
    await save.click();
    const saveResponse = await saveResponsePromise;
    if (!saveResponse.ok()) throw new Error(`Saving the coordination record returned HTTP ${saveResponse.status()}`);

    const authoredStatusIdsAfterSave = await fetchAuthoredStatusIds(account.id);
    requireUnchangedStatusIds(
      authoredStatusIdsBefore,
      authoredStatusIdsAfterSave,
      'Saving a coordination record unexpectedly changed authored statuses',
    );
    await audit.directPass('save-without-posting');

    const discuss = card.getByRole('link', { name: actionLabel });
    await audit.requireVisibleControl(actionLabel, discuss);
    await Promise.all([
      page.waitForURL(url => url.pathname === `/posts/${statusId}`, { timeout: 60000 }),
      discuss.click(),
    ]);
    await page.getByText('Post Details', { exact: true }).first().waitFor({ timeout: 60000 });
    await page.getByText(renderedHeading, { exact: true }).first().waitFor({ timeout: 60000 });
    const reply = page.getByRole('button', { name: 'Reply' }).first();
    await audit.requireVisibleControl('Reply about this offer or request', reply);
    await reply.click();
    const discussionInstrument = page.locator('form').filter({
      has: page.locator('[contenteditable="true"]'),
    }).last();
    const editor = discussionInstrument.locator('[contenteditable="true"]');
    await audit.requireVisibleControl('Coordination discussion editor', editor);
    await audit.requireNaturalInstrument('coordination discussion', discussionInstrument);
    await editor.click();
    await editor.pressSequentially(replyText);
    const publish = page.getByRole('button', { name: /^Post!?$/ }).last();
    await audit.requireVisibleControl('Send coordination reply', publish);
    const replyResponsePromise = page.waitForResponse(
      response => response.request().method() === 'POST'
        && responsePath(response) === '/api/v1/statuses',
      { timeout: 30000 },
    );
    await publish.click();
    const replyResponse = await replyResponsePromise;
    if (!replyResponse.ok()) throw new Error(`Sending the coordination reply returned HTTP ${replyResponse.status()}`);
    const replyStatus = await asJson(replyResponse);
    if (!replyStatus.id || !replyStatus.uri || replyStatus.in_reply_to_id !== statusId) {
      throw new Error('Coordination reply did not retain the selected record as its local parent');
    }
    await page.getByText(replyText, { exact: false }).first().waitFor({ timeout: 30000 });
    await audit.directPass('respond-in-context');
    audit.finish([
      'discover-offer-or-request',
      'understand-coordination-in-plain-language',
      'save-without-posting',
      'respond-in-context',
    ]);
    await page.waitForTimeout(1000);
    process.stdout.write(JSON.stringify({
      action,
      browserErrors,
      httpErrors,
      replyId: String(replyStatus.id),
      replyUri: replyStatus.uri,
      serverErrors,
      statusCountBefore: authoredStatusIdsBefore.size,
      webSockets,
    }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    console.error(JSON.stringify({
      coordinationBrowserFailure: {
        bodyText: bodyText.slice(0, 4000),
        browserErrors,
        error: String(error),
        httpErrors,
        serverErrors,
        url: page.url(),
        webSockets,
      },
    }));
    throw error;
  } finally {
    await browser.close();
  }
};

module.exports = { participantConfirmation, requirePrivateResponse, conversationTarget };

Object.assign(module.exports, { coordinationSearchResult, openCoordinationDetails });

if (require.main === module) {
  main().catch((error) => {
    console.error(error);
    process.exit(1);
  });
}

/* end of unfathomably-coordination-workflow-browser.cjs */
