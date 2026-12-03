/*
 * Unfathomably native event browser workflow
 * -------------------------------------------
 *
 * File: unfathomably-event-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Exercise a federated event through the visible Unfathomably interface.
 *
 * Responsibilities:
 *
 *   - create an event with the normal calendar editor when requested
 *   - edit an owned event with the normal Manage Event calendar editor
 *   - prove visible edit failure, retry, and concurrent-tab convergence
 *   - delete an owned event through its visible event actions menu
 *   - discover an event by its human title
 *   - prove that time and place are visible before opening protocol details
 *   - verify the generated calendar download
 *   - join or leave through the event action button
 *   - reject browser, request, and backend errors during the task
 *
 * This file intentionally does NOT contain:
 *
 *   - stock-peer API or database assertions
 *   - production credentials
 *   - direct ActivityPub or Mastodon API mutations
 */

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.EVENT_TOKEN;
const platform = process.env.EVENT_PLATFORM;
const eventTitle = process.env.EVENT_TITLE;
const eventGroupId = process.env.EVENT_GROUP_ID || '';
const locationQuery = process.env.EVENT_LOCATION_QUERY || '';
const expectedPlace = process.env.EVENT_EXPECTED_PLACE;
const action = process.env.EVENT_ACTION;
const editedTitle = process.env.EVENT_EDITED_TITLE;
const eventStatusId = process.env.EVENT_STATUS_ID;
const proveAdverseEdit = process.env.EVENT_PROVE_ADVERSE_EDIT === '1';
const proveConcurrentEdit = process.env.EVENT_PROVE_CONCURRENT_EDIT === '1';
const replyText = process.env.EVENT_REPLY_TEXT;

const asJson = async (response) => {
  const text = await response.text();

  try {
    return JSON.parse(text);
  } catch (_error) {
    throw new Error(`Expected JSON from ${response.url()}, received ${text.slice(0, 200)}`);
  }
};

const responsePath = (response) => new URL(response.url()).pathname;

const readDownload = async (download) => {
  const stream = await download.createReadStream();
  const chunks = [];

  for await (const chunk of stream) chunks.push(chunk);

  return Buffer.concat(chunks).toString('utf8');
};

const main = async () => {
  const allowedActions = ['create', 'delete', 'edit', 'join', 'leave', 'reply', 'react', 'unreact'];

  if (!site || !token || !platform || !eventTitle || !expectedPlace || !allowedActions.includes(action)) {
    throw new Error('Event browser workflow environment is incomplete');
  }

  if (action === 'reply' && !replyText) throw new Error('Event reply text is missing');
  if (action === 'edit' && !editedTitle) throw new Error('Edited event title is missing');
  if (action === 'delete' && !eventStatusId) throw new Error('Event deletion status ID is missing');

  const verifyResponse = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  });

  if (!verifyResponse.ok) throw new Error(`Credential verification returned ${verifyResponse.status}`);

  const account = await verifyResponse.json();
  let organizerGroups = [];

  if (action === 'create' && eventGroupId) {
    const groupsResponse = await fetch(`${site}/api/v1/groups`, {
      headers: { authorization: `Bearer ${token}` },
    });

    if (!groupsResponse.ok) {
      throw new Error(`Organizer group listing returned ${groupsResponse.status}`);
    }

    organizerGroups = await groupsResponse.json();

    if (!organizerGroups.some(group => String(group.id) === eventGroupId)) {
      throw new Error(`Organizer group listing omitted ${eventGroupId}`);
    }
  }

  const statusCountBefore = Number(account.statuses_count || 0);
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
  const context = await browser.newContext({ ignoreHTTPSErrors: true, acceptDownloads: true });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, platform);
  const browserErrors = [];
  const expectedBrowserErrors = [];
  const expectedHttpErrors = [];
  const httpErrors = [];
  const serverErrors = [];
  const webSockets = [];
  let adverseEditInFlight = false;

  const observePage = (observedPage) => {
    observedPage.on('console', (message) => {
      if (message.type() !== 'error') return;

      const text = message.text();
      if (adverseEditInFlight && text.startsWith('Failed to load resource:') && text.includes('409 (Conflict)')) {
        expectedBrowserErrors.push(text);
        return;
      }

      browserErrors.push(text);
    });
    observedPage.on('pageerror', (error) => browserErrors.push(error.stack || String(error)));
    observedPage.on('response', (response) => {
      const expectedEditFailure = proveAdverseEdit
        && action === 'edit'
        && response.status() === 409
        && response.request().method() === 'PUT'
        && responsePath(response).startsWith('/api/v1/pleroma/events/');

      if (expectedEditFailure) {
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

  const findEventCard = async (targetPage, targetAudit, title, recordDiscovery = false) => {
    await targetPage.goto(`${site}/worlds/events?view=search`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    const moreWays = targetPage.getByText('More ways to find things', { exact: true });
    await moreWays.waitFor({ state: 'visible', timeout: 60000 });
    await moreWays.click();
    const search = targetPage.getByLabel('Search upcoming events');
    await search.waitFor({ state: 'visible', timeout: 60000 });
    await targetAudit.requireVisibleControl('Search upcoming events', search);
    await search.fill(title);
    const submitSearch = targetPage.getByRole('button', { name: 'Search events' });
    await targetAudit.requireVisibleControl('Search events', submitSearch);
    await submitSearch.click();

    const card = targetPage.locator('article:visible').filter({ hasText: title }).first();
    await card.waitFor({ timeout: 90000 });
    await card.getByText(title, { exact: true }).first().waitFor({ timeout: 30000 });
    await card.getByText(expectedPlace, { exact: false }).first().waitFor({ timeout: 30000 });
    await card.locator('time').first().waitFor({ timeout: 30000 });

    if (recordDiscovery) {
      targetAudit.pass('discover-event-by-title');
      targetAudit.pass('understand-time-and-place');
    }

    return card;
  };

  const openEventLocally = async (targetPage, targetAudit, card, title) => {
    const openLocal = card.getByRole('link', {
      name: /Open and RSVP here|Request attendance here|Open invitation here|Open event here/,
    });
    await targetAudit.requireVisibleControl('Open event locally', openLocal);
    await openLocal.click();
    await targetPage.waitForURL(/\/(?:events|posts)\//, { timeout: 60000 });
    await targetPage.getByText(title, { exact: true }).first().waitFor({ timeout: 60000 });
    await targetAudit.requireAbsentPrimaryField(
      'ActivityPub URL',
      targetPage.getByLabel('ActivityPub URL', { exact: true }),
    );
    await targetAudit.requireAbsentPrimaryField('Actor URI', targetPage.getByLabel('Actor URI', { exact: true }));

  };

  const openEventEditor = async (targetPage, targetAudit) => {
    const manage = targetPage.getByRole('button', { name: 'Manage', exact: true });
    await targetAudit.requireVisibleControl('Manage event', manage);
    await manage.click();

    const modal = targetPage.getByRole('dialog').filter({ hasText: 'Manage event' }).first();
    await modal.waitFor({ timeout: 30000 });
    const editor = modal.locator('form').first();
    await targetAudit.requireNaturalInstrument('event editor', editor);
    const name = modal.getByLabel('Event name', { exact: true });
    const description = modal.getByLabel('Event description', { exact: true });
    const update = modal.getByRole('button', { name: 'Update', exact: true });
    await targetAudit.requireVisibleControl('Event name', name);
    await targetAudit.requireVisibleControl('Event description', description);
    await targetAudit.requireVisibleControl('Update event', update);
    await name.fill(editedTitle);
    await description.fill(`Updated through the ${platform} native event workflow`);

    return { description, editor, modal, name, update };
  };

  observePage(page);

  try {
    if (action === 'create') {
      await page.goto(`${site}/worlds/events?view=create`, { waitUntil: 'domcontentloaded', timeout: 60000 });
      const launcher = page.getByRole('button', { name: 'Open event creator' });
      await launcher.waitFor({ state: 'visible', timeout: 60000 });
      await audit.requireVisibleControl('Open event creator', launcher);
      await launcher.click();

      const modal = page.getByRole('dialog').filter({ hasText: 'Create new event' }).first();
      await modal.waitFor({ timeout: 30000 });
      const editor = modal.locator('form').first();
      await audit.requireNaturalInstrument('event editor', editor);

      const name = modal.getByLabel('Event name', { exact: true });
      await audit.requireVisibleControl('Event name', name);
      await name.fill(eventTitle);

      const description = modal.getByLabel('Event description', { exact: true });
      await audit.requireVisibleControl('Event description', description);
      await description.fill(`Created through the ${platform} native event workflow`);

      if (locationQuery) {
        if (!expectedPlace) throw new Error('Expected event place is missing');

        const locationSearch = modal.getByPlaceholder('Find an address', { exact: true });
        await audit.requireVisibleControl('Event location search', locationSearch);

        const locationResponsePromise = page.waitForResponse(
          response => response.request().method() === 'GET'
            && responsePath(response) === '/api/v1/pleroma/search/location',
          { timeout: 60000 },
        );
        await locationSearch.fill(locationQuery);
        const locationResponse = await locationResponsePromise;
        if (!locationResponse.ok()) {
          throw new Error(`Searching for the event location returned HTTP ${locationResponse.status()}`);
        }

        // AutosuggestInput renders results in a document-level portal outside the modal.
        const locationSuggestion = page.getByText(expectedPlace, { exact: false }).last();
        await audit.requireVisibleControl('Event location result', locationSuggestion);
        await locationSuggestion.click();
      }

      if (eventGroupId) {
        const organizer = modal.getByLabel('Hosted by', { exact: true });
        await audit.requireVisibleControl('Hosted by', organizer);
        await organizer.selectOption(eventGroupId);

        if (await organizer.inputValue() !== eventGroupId) {
          throw new Error('The event organizer selector did not retain the chosen group');
        }
      }

      const startTime = modal.locator('input[type="datetime-local"]').first();
      await audit.requireVisibleControl('Event start date', startTime);
      const futureStart = new Date(Date.now() + 2 * 60 * 60 * 1000);
      futureStart.setSeconds(0, 0);
      await startTime.fill(futureStart.toISOString().slice(0, 16));

      const create = modal.getByRole('button', { name: 'Create', exact: true });
      await audit.requireVisibleControl('Create event', create);
      const responsePromise = page.waitForResponse(
        response => response.request().method() === 'POST'
          && responsePath(response) === '/api/v1/pleroma/events',
        { timeout: 30000 },
      );
      const streamCheckpoint = audit.streamCheckpoint();
      await create.click();
      const createResponse = await responsePromise;
      if (!createResponse.ok()) {
        throw new Error(`Creating the event returned HTTP ${createResponse.status()}`);
      }

      const eventStatus = await asJson(createResponse);
      if (eventStatus?.pleroma?.event?.name !== eventTitle) {
        throw new Error('Created event response omitted the requested event name');
      }

      const eventLocation = eventStatus?.pleroma?.event?.location || null;
      if (locationQuery && !eventLocation?.name?.toLowerCase().includes(expectedPlace.toLowerCase())) {
        throw new Error('Created event response omitted the selected event location');
      }

      await modal.waitFor({ state: 'hidden', timeout: 30000 });
      await audit.requireStreamUpdate(streamCheckpoint, 'created event');
      await audit.directPass('create-event-from-calendar-editor');
      audit.finish(['create-event-from-calendar-editor']);
      await page.waitForTimeout(1000);
      process.stdout.write(JSON.stringify({
        action,
        browserErrors,
        eventId: String(eventStatus.id),
        eventUri: eventStatus.uri,
        eventLocation,
        organizerGroupId: eventGroupId || null,
        httpErrors,
        organizerGroups: organizerGroups.map(group => ({
          id: String(group.id),
          role: group.relationship?.role || null,
        })),
        serverErrors,
        webSockets,
      }));
      return;
    }

    const gancioFixturePlace = eventTitle.includes('to Gancio ') ? 'Ottawa' : undefined;
    const card = await findEventCard(page, audit, eventTitle, true, gancioFixturePlace);

    if (['join', 'reply'].includes(action)) {
      const addToCalendar = card.getByRole('button', { name: 'Add to calendar' });
      await audit.requireVisibleControl('Add to calendar', addToCalendar);
      await audit.requireNaturalInstrument('event calendar', addToCalendar);
      const downloadPromise = page.waitForEvent('download', { timeout: 30000 });
      await addToCalendar.click();
      const download = await downloadPromise;
      const calendar = await readDownload(download);

      if (!download.suggestedFilename().endsWith('.ics')) {
        throw new Error(`Calendar download used unexpected filename ${download.suggestedFilename()}`);
      }

      if (!calendar.includes('BEGIN:VCALENDAR') || !calendar.includes(`SUMMARY:${eventTitle}`)) {
        throw new Error('Calendar download omitted the event title or VCALENDAR envelope');
      }

      await audit.directPass('add-event-to-calendar');
    }

    await openEventLocally(page, audit, card, eventTitle);

    let result = {};

    if (action === 'edit') {
      const firstEditor = await openEventEditor(page, audit);

      if (proveAdverseEdit) {
        const expectedMessage = 'This event changed elsewhere. Review it and try again.';
        const routePattern = '**/api/v1/pleroma/events/*';
        const rejectStaleEdit = route => route.fulfill({
          body: JSON.stringify({ error: expectedMessage }),
          contentType: 'application/json',
          status: 409,
        });
        await page.route(routePattern, rejectStaleEdit);
        const rejectedResponsePromise = page.waitForResponse(
          response => response.request().method() === 'PUT'
            && response.status() === 409
            && responsePath(response).startsWith('/api/v1/pleroma/events/'),
          { timeout: 30000 },
        );
        audit.allowConsoleErrorOnce(
          'Failed to load resource: the server responded with a status of 409 (Conflict)',
        );
        adverseEditInFlight = true;
        await firstEditor.update.click();
        await rejectedResponsePromise;
        await page.getByText(expectedMessage, { exact: true }).waitFor({ timeout: 30000 });
        await firstEditor.modal.waitFor({ state: 'visible', timeout: 30000 });
        adverseEditInFlight = false;
        await page.unroute(routePattern, rejectStaleEdit);

        if (await firstEditor.update.isDisabled()) {
          throw new Error('Event update remained disabled after a recoverable conflict');
        }
      }

      const editPages = [{ audit, editor: firstEditor, page }];

      if (proveConcurrentEdit) {
        const concurrentPage = await context.newPage();
        observePage(concurrentPage);
        const concurrentAudit = createNativeWorkflowAudit(concurrentPage, platform);
        const concurrentCard = await findEventCard(concurrentPage, concurrentAudit, eventTitle);
        await openEventLocally(concurrentPage, concurrentAudit, concurrentCard, eventTitle);
        const concurrentEditor = await openEventEditor(concurrentPage, concurrentAudit);
        editPages.push({ audit: concurrentAudit, editor: concurrentEditor, page: concurrentPage });
      }

      const responsePromises = editPages.map(({ page: editPage }) => editPage.waitForResponse(
        response => response.request().method() === 'PUT'
          && responsePath(response).startsWith('/api/v1/pleroma/events/'),
        { timeout: 30000 },
      ));
      const streamCheckpoints = editPages.map(({ audit: editAudit }) => editAudit.streamCheckpoint());
      await Promise.all(editPages.map(({ editor }) => editor.update.click()));
      const updateResponses = await Promise.all(responsePromises);
      const eventStatuses = [];

      for (const updateResponse of updateResponses) {
        if (!updateResponse.ok()) {
          throw new Error(`Updating the event returned HTTP ${updateResponse.status()}`);
        }

        const eventStatus = await asJson(updateResponse);
        if (!eventStatus?.account?.id) {
          throw new Error('Updated event response omitted the account required to import the status');
        }
        if (eventStatus?.id !== eventStatusId) {
          throw new Error(`Updated event response targeted ${eventStatus?.id || 'no status ID'} instead of ${eventStatusId}`);
        }
        if (eventStatus?.pleroma?.event?.name !== editedTitle) {
          throw new Error('Updated event response omitted the revised event name');
        }
        eventStatuses.push(eventStatus);
      }

      await Promise.all(editPages.map(({ editor }) => editor.modal.waitFor({ state: 'hidden', timeout: 30000 })));
      await Promise.all(editPages.map(({ page: editPage }) => (
        editPage.waitForFunction(
          (title) => Boolean(document.body && document.body.innerText.includes(title)),
          editedTitle,
          { timeout: 30000 },
        )
      )));
      await Promise.all(editPages.map(({ audit: editAudit }, index) => (
        editAudit.requireStreamUpdate(streamCheckpoints[index], 'edited event')
      )));
      await Promise.all(editPages.map(({ page: editPage }) => (
        editPage.waitForFunction(
          (title) => Boolean(document.body && document.body.innerText.includes(title)),
          editedTitle,
          { timeout: 30000 },
        )
      )));

      const credentialsAfterEdit = await asJson(await fetch(`${site}/api/v1/accounts/verify_credentials`, {
        headers: { authorization: `Bearer ${token}` },
      }));
      if (Number(credentialsAfterEdit.statuses_count || 0) !== statusCountBefore) {
        throw new Error('Editing an event unexpectedly published another status');
      }

      if (proveAdverseEdit && (expectedHttpErrors.length !== 1 || expectedBrowserErrors.length !== 1)) {
        throw new Error('The event workflow did not observe exactly one recoverable HTTP and browser edit conflict');
      }

      for (const { page: editPage } of editPages.slice(1)) await editPage.close();

      await audit.directPass('edit-event-from-calendar-editor');
      audit.finish([
        'discover-event-by-title',
        'understand-time-and-place',
        'edit-event-from-calendar-editor',
      ]);
      result = {
        concurrentStatuses: updateResponses.map(response => response.status()),
        editedTitle,
        eventId: String(eventStatuses[0].id),
        eventUri: eventStatuses[0].uri,
        expectedBrowserErrors,
        expectedHttpErrors,
      };
    } else if (action === 'delete') {
      const actions = page.getByRole('button', { name: 'More event actions', exact: true });
      await audit.requireVisibleControl('More event actions', actions);
      await audit.requireNaturalInstrument('event actions menu', actions);
      await actions.click();
      const deleteEvent = page.getByRole('menuitem', { name: 'Delete', exact: true });
      await audit.requireVisibleControl('Delete event', deleteEvent);
      await deleteEvent.click();

      const confirmation = page.getByRole('dialog').filter({ hasText: 'Delete event' }).first();
      await confirmation.waitFor({ timeout: 30000 });
      const confirmDelete = confirmation.getByRole('button', { name: 'Delete', exact: true });
      await audit.requireVisibleControl('Confirm event deletion', confirmDelete);
      const deleteResponsePromise = page.waitForResponse(
        response => response.request().method() === 'DELETE'
          && responsePath(response) === `/api/v1/statuses/${eventStatusId}`,
        { timeout: 30000 },
      );
      const streamCheckpoint = audit.streamCheckpoint();
      await confirmDelete.click();
      const deleteResponse = await deleteResponsePromise;
      if (!deleteResponse.ok()) throw new Error(`Deleting the event returned HTTP ${deleteResponse.status()}`);
      await audit.requireStreamUpdate(streamCheckpoint, 'deleted event');

      const deletedStatus = await fetch(`${site}/api/v1/statuses/${eventStatusId}`, {
        headers: { authorization: `Bearer ${token}` },
      });
      if (deletedStatus.status !== 404) {
        throw new Error(`Deleted event remained available with HTTP ${deletedStatus.status}`);
      }

      await audit.directPass('delete-event');
      audit.finish([
        'discover-event-by-title',
        'understand-time-and-place',
        'delete-event',
      ]);
      result = { eventId: eventStatusId };
    } else if (['react', 'unreact'].includes(action)) {
      const like = page.getByRole('button', { name: 'Like' }).first();
      await audit.requireVisibleControl('Like event', like);
      await audit.requireNaturalInstrument('event action bar', like);
      const reactionResponsePromise = page.waitForResponse(
        response => ['POST', 'DELETE'].includes(response.request().method())
          && (
            responsePath(response).includes('/reactions/')
            || responsePath(response).endsWith('/favourite')
            || responsePath(response).endsWith('/unfavourite')
          ),
        { timeout: 30000 },
      );
      await like.click();
      const reactionResponse = await reactionResponsePromise;

      if (!reactionResponse.ok()) {
        throw new Error(`The visible Like control returned HTTP ${reactionResponse.status()}`);
      }

      await audit.directPass(action === 'react' ? 'like-event' : 'unlike-event');
      audit.finish([
        'discover-event-by-title',
        'understand-time-and-place',
        action === 'react' ? 'like-event' : 'unlike-event',
      ]);
      result = { reactionPath: responsePath(reactionResponse) };
    } else if (action === 'reply') {
      const reply = page.getByRole('button', { name: 'Reply' }).first();
      await audit.requireVisibleControl('Reply', reply);
      await reply.click();
      const editor = page.locator('[contenteditable="true"]').first();
      await audit.requireVisibleControl('Event discussion editor', editor);
      const discussion = editor.locator('xpath=ancestor::form[1]');
      await audit.requireNaturalInstrument('event discussion', discussion);
      await editor.fill(replyText);
      const publish = page.getByRole('button', { name: /^Post!?$/ }).last();
      await audit.requireVisibleControl('Publish event reply', publish);
      const responsePromise = page.waitForResponse(
        response => response.request().method() === 'POST'
          && responsePath(response) === '/api/v1/statuses',
        { timeout: 30000 },
      );
      await publish.click();
      const replyResponse = await responsePromise;

      if (!replyResponse.ok()) {
        throw new Error(`Publishing the event reply returned HTTP ${replyResponse.status()}`);
      }

      const replyStatus = await asJson(replyResponse);
      await page.getByText(replyText, { exact: false }).first().waitFor({ timeout: 30000 });
      result = { replyId: String(replyStatus.id), replyUri: replyStatus.uri };
      await audit.directPass('discuss-event');
      audit.finish([
        'discover-event-by-title',
        'understand-time-and-place',
        'add-event-to-calendar',
        'discuss-event',
      ]);
    } else {
      const actionName = action === 'join' ? 'Participate' : 'Going';
      const nextName = action === 'join' ? 'Going' : 'Participate';
      const actionSuffix = action === 'join' ? '/join' : '/leave';
      const eventAction = page.getByRole('button', { name: actionName }).first();
      await audit.requireVisibleControl(actionName, eventAction);
      await audit.requireNaturalInstrument('attendance controls', eventAction);
      const responsePromise = page.waitForResponse(
        response => response.request().method() === 'POST'
          && responsePath(response).startsWith('/api/v1/pleroma/events/')
          && responsePath(response).endsWith(actionSuffix),
        { timeout: 30000 },
      );
      await eventAction.click();
      const actionResponse = await responsePromise;

      if (!actionResponse.ok()) {
        throw new Error(`${actionName} returned HTTP ${actionResponse.status()}`);
      }

      const eventStatus = await asJson(actionResponse);
      await page.getByRole('button', { name: nextName }).first().waitFor({ timeout: 30000 });

      const joinedResponse = await fetch(`${site}/api/v1/pleroma/events/joined_events`, {
        headers: { authorization: `Bearer ${token}` },
      });
      if (!joinedResponse.ok) throw new Error(`Joined-events verification returned ${joinedResponse.status}`);
      const joinedEvents = await joinedResponse.json();
      const isJoined = joinedEvents.some(event => String(event.id) === String(eventStatus.id));

      if ((action === 'join') !== isJoined) {
        throw new Error(`Joined-events state did not converge after ${action}`);
      }

      await audit.directPass(action === 'join' ? 'attend-event' : 'leave-event');
      audit.finish(action === 'join'
        ? ['discover-event-by-title', 'understand-time-and-place', 'add-event-to-calendar', 'attend-event']
        : ['discover-event-by-title', 'understand-time-and-place', 'leave-event']);
      result = { eventId: String(eventStatus.id) };
    }

    await page.waitForTimeout(1000);
    process.stdout.write(JSON.stringify({
      action,
      browserErrors,
      expectedHttpErrors,
      httpErrors,
      serverErrors,
      webSockets,
      ...result,
    }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    console.error(JSON.stringify({
      eventBrowserFailure: {
        action,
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

main().catch((error) => {
  console.error(error);
  process.exit(1);
});

/* end of unfathomably-event-workflow-browser.cjs */
