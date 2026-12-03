/*
 * Project: Unfathomably federation smoke tests
 * ------------------------------------------------------------
 *
 * File: unfathomably-vervis-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Prove that an ordinary user can create a stock Vervis ticket tracker,
 *   discover it in Unfathomably, file an issue, and open the accepted issue
 *   in both applications without entering ActivityPub or ForgeFed documents.
 *
 * Responsibilities:
 *
 *   * provision the disposable stock account through Vervis's client API
 *   * create the stock Vervis factory and ticket tracker through visible forms
 *   * authenticate the disposable Unfathomably browser session
 *   * discover the known tracker and use its visible File issue action
 *   * require a causal authenticated stream update for the local Ticket
 *   * verify Vervis's authoritative accepted ticket in both user interfaces
 *   * report browser, HTTP, WebSocket, and natural-instrument evidence
 *
 * This file intentionally does NOT contain:
 *
 *   * direct database seeding
 *   * hand-authored ActivityPub or ForgeFed payloads
 *   * NodeInfo software-name spoofing
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.VERVIS_WORKFLOW_TOKEN;
const vervisSite = process.env.VERVIS_WORKFLOW_SITE;
const vervisUsername = process.env.VERVIS_WORKFLOW_USERNAME || 'forgefednative';
const vervisPassword = process.env.VERVIS_WORKFLOW_PASSWORD || 'VervisNativePass123';
const trackerTitle = process.env.VERVIS_WORKFLOW_TRACKER_TITLE || 'Unfathomably Smoke Tracker';

for (const [name, value] of Object.entries({
  NATIVE_WORKFLOW_SITE: site,
  VERVIS_WORKFLOW_SITE: vervisSite,
  VERVIS_WORKFLOW_TOKEN: token,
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

const waitForAccountResolution = async (trackerUrl) => {
  const deadline = Date.now() + 90000;
  let lastStatus = 0;
  let lastBody = '';

  while (Date.now() < deadline) {
    const url = new URL('/api/v2/search', site);
    url.searchParams.set('q', trackerUrl);
    url.searchParams.set('resolve', 'true');
    url.searchParams.set('type', 'accounts');

    const response = await fetch(url, {
      headers: { Authorization: `Bearer ${token}`, Accept: 'application/json' },
    });
    lastStatus = response.status;
    lastBody = await response.text();

    if (response.ok) {
      const data = JSON.parse(lastBody);
      if (data.accounts?.[0]?.id) return data.accounts[0];
    }

    await new Promise(resolve => setTimeout(resolve, 1000));
  }

  throw new Error(`Tracker resolution did not complete: HTTP ${lastStatus} ${lastBody}`);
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

  const browserErrors = [];
  const httpErrors = [];
  const serverErrors = [];
  const webSockets = [];
  const instrument = (page) => {
    page.on('pageerror', error => browserErrors.push(String(error)));
    page.on('console', (message) => {
      if (message.type() === 'error') browserErrors.push(message.text());
    });
    page.on('response', (response) => {
      if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
      if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
    });
    page.on('websocket', socket => webSockets.push(socket.url()));
  };

  const vervisPage = await context.newPage();
  instrument(vervisPage);

  try {
    /*
     * Vervis exposes two registration paths. Its client endpoint calls the
     * application's complete account verifier, which launches the new Person
     * actor and publishes the Create-self activity required by Factory grants.
     * The yesod-auth-account HTML form in Vervis 0.1 only marks the account as
     * verified, leaving that native actor initialization incomplete.
     */
    const redirectUri = 'urn:ietf:wg:oauth:2.0:oob';
    const appResponse = await context.request.post(`${vervisSite}/oauth/apps`, {
      headers: { Accept: 'application/json', 'Content-Type': 'application/x-www-form-urlencoded' },
      form: {
        client_name: 'Unfathomably Vervis smoke fixture',
        redirect_uris: redirectUri,
      },
    });
    if (!appResponse.ok()) {
      throw new Error(`Vervis application registration returned ${appResponse.status()}: ${await appResponse.text()}`);
    }
    const app = await appResponse.json();
    if (!app.client_id || !app.client_secret) {
      throw new Error('Vervis application registration omitted client credentials');
    }

    const appTokenResponse = await context.request.post(`${vervisSite}/oauth/token`, {
      headers: { Accept: 'application/json', 'Content-Type': 'application/x-www-form-urlencoded' },
      form: {
        client_id: app.client_id,
        client_secret: app.client_secret,
        redirect_uri: redirectUri,
        grant_type: 'client_credentials',
      },
    });
    if (!appTokenResponse.ok()) {
      throw new Error(`Vervis application token returned ${appTokenResponse.status()}: ${await appTokenResponse.text()}`);
    }
    const appToken = await appTokenResponse.json();
    if (!appToken.access_token) throw new Error('Vervis application token response omitted access_token');

    const registrationResponse = await context.request.post(`${vervisSite}/register`, {
      headers: {
        Accept: 'application/json',
        Authorization: `Bearer ${appToken.access_token}`,
        'Content-Type': 'application/x-www-form-urlencoded',
      },
      form: {
        username: vervisUsername,
        passphrase: vervisPassword,
        email: `${vervisUsername}@example.test`,
      },
    });
    if (!registrationResponse.ok()) {
      throw new Error(`Vervis account registration returned ${registrationResponse.status()}: ${await registrationResponse.text()}`);
    }
    const registration = await registrationResponse.json();
    if (registration.email_sent !== false) {
      throw new Error('Vervis fixture account did not complete immediate native actor initialization');
    }

    await vervisPage.goto(`${vervisSite}/auth/login`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    await vervisPage.getByLabel('Username').fill(vervisUsername);
    await vervisPage.getByLabel('Password').fill(vervisPassword);
    await Promise.all([
      vervisPage.waitForLoadState('domcontentloaded'),
      vervisPage.getByRole('button', { name: 'Log In', exact: true }).click(),
    ]);

    await vervisPage.goto(`${vervisSite}/new-factory`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    await vervisPage.getByLabel('Name*').fill('Unfathomably Smoke Factory');
    await vervisPage.getByLabel('Description*').fill('Browser-created stock Vervis federation fixture');
    await Promise.all([
      vervisPage.waitForLoadState('domcontentloaded'),
      vervisPage.locator('form input[type="submit"]').click(),
    ]);

    let factoryReady = false;
    const factoryDeadline = Date.now() + 120000;
    let factoryPollDelay = 1000;
    while (Date.now() < factoryDeadline) {
      await vervisPage.goto(`${vervisSite}/new-deck`, {
        waitUntil: 'domcontentloaded',
        timeout: 60000,
      });
      if (await vervisPage.getByLabel('Factory*').locator('option').count() > 0) {
        factoryReady = true;
        break;
      }
      // The form is server-rendered, so reloading is needed after peer ingestion.
      // Back off during the bounded wait instead of polling the Vervis UI every second.
      await new Promise(resolve => setTimeout(resolve, factoryPollDelay));
      factoryPollDelay = Math.min(factoryPollDelay * 2, 15000);
    }
    if (!factoryReady) {
      throw new Error('The stock Vervis Factory did not become available to its TicketTracker form');
    }
    await vervisPage.getByLabel('Name*').fill(trackerTitle);
    await vervisPage.getByLabel('Description*').fill('Issues accepted from the Unfathomably human workflow');
    await vervisPage.getByLabel('Factory*').selectOption({ index: 0 });
    await Promise.all([
      vervisPage.waitForURL(url => /\/decks\/[^/]+\/?$/.test(url.pathname), { timeout: 60000 }),
      vervisPage.locator('form input[type="submit"]').click(),
    ]);

    const trackerUrl = new URL(vervisPage.url());
    trackerUrl.search = '';
    trackerUrl.hash = '';
    const tracker = trackerUrl.toString().replace(/\/$/, '');
    await vervisPage.getByText(trackerTitle, { exact: true }).first().waitFor({ timeout: 60000 });

    const resolvedAccount = await waitForAccountResolution(tracker);
    await vervisPage.close();

    const page = await context.newPage();
    instrument(page);
    const audit = createNativeWorkflowAudit(page, 'vervis');
    const suffix = Date.now();
    const issueTitle = `Vervis browser issue ${suffix}`;

    await page.goto(`${site}/worlds/development`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    await page.getByRole('heading', { name: 'Received ForgeFed resources', exact: true }).waitFor({ timeout: 60000 });
    await audit.requireAuthenticatedStreamReady();

    const discoverySearch = page.getByLabel('Search received development resources');
    await discoverySearch.fill(trackerTitle);
    await page.getByRole('button', { name: 'Search received work', exact: true }).click();

    const fileIssue = page.getByRole('link', { name: 'File issue', exact: true }).first();
    await audit.requireVisibleControl('File an issue against the Vervis tracker', fileIssue);
    await audit.requireNaturalInstrument('received Vervis tracker card', fileIssue.locator('xpath=ancestor::article[1]'));
    await fileIssue.click();

    const issueName = page.getByLabel('Issue title');
    await issueName.waitFor({ state: 'visible', timeout: 60000 });
    const issueForm = issueName.locator('xpath=ancestor::form[1]');
    await audit.requireNaturalInstrument('remote tracker issue editor', issueForm);
    await page.getByText('Filing against', { exact: true }).waitFor({ timeout: 30000 });
    await issueName.fill(issueTitle);
    await page.getByLabel('Issue details').fill(
      'The stock tracker must retain this browser-authored issue and return its authoritative identity.',
    );
    await page.getByLabel('Ticket type').selectOption('bug');
    await page.getByLabel('Impact').selectOption('high');
    await page.getByLabel('Topics').fill('forgefed, browser, interoperability');

    const repository = page.getByLabel('Project repository or project page');
    if ((await repository.inputValue()) !== tracker) await repository.fill(tracker);

    const responsePromise = page.waitForResponse(
      response => response.request().method() === 'POST'
        && responsePath(response) === '/api/v1/discovery/native-objects',
      { timeout: 30000 },
    );
    const streamCheckpoint = audit.streamCheckpoint();
    await page.getByRole('button', { name: 'Publish ticket', exact: true }).last().click();
    const issueStatus = await responseJson(await responsePromise);
    if (!issueStatus.id || !issueStatus.uri) {
      throw new Error('Filing the Vervis issue did not return a local Ticket identity');
    }
    await page.getByText('Published successfully.', { exact: false }).waitFor({ timeout: 30000 });
    await audit.requireStreamUpdate(streamCheckpoint, 'filed Vervis issue');
    await audit.directPass('file-stock-vervis-issue');

    let remoteTicket = '';
    const acceptanceDeadline = Date.now() + 90000;
    while (Date.now() < acceptanceDeadline) {
      const statusResponse = await fetch(`${site}/api/v1/statuses/${issueStatus.id}`, { headers });
      if (!statusResponse.ok) throw new Error(`Local Ticket lookup returned ${statusResponse.status}`);
      const status = await statusResponse.json();
      remoteTicket = status.pleroma?.native?.fields?.remote_ticket || '';
      if (remoteTicket) break;
      await new Promise(resolve => setTimeout(resolve, 1000));
    }
    if (!remoteTicket.startsWith(`${vervisSite}/decks/`) || !remoteTicket.includes('/tickets/')) {
      throw new Error(`Vervis did not return an authoritative remote ticket: ${remoteTicket || 'missing'}`);
    }

    await page.goto(`${site}/@${account.acct}/posts/${issueStatus.id}`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    await page.getByText(issueTitle, { exact: true }).first().waitFor({ timeout: 60000 });
    const showDetails = page.getByRole('button', { name: 'Show all details', exact: true });
    if (await showDetails.isVisible().catch(() => false)) await showDetails.click();
    await page.getByText('Issue on tracker', { exact: true }).waitFor({ timeout: 30000 });
    const acceptedLink = page.locator(`a[href="${remoteTicket}"]`).first();
    await audit.requireVisibleControl('accepted issue on stock tracker', acceptedLink);

    const acceptedPage = await context.newPage();
    instrument(acceptedPage);
    await acceptedPage.goto(remoteTicket, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await acceptedPage.getByText(issueTitle, { exact: true }).first().waitFor({ timeout: 60000 });
    await acceptedPage.close();
    await audit.directPass('accept-stock-vervis-issue');

    audit.finish(['file-stock-vervis-issue', 'accept-stock-vervis-issue']);

    process.stdout.write(JSON.stringify({
      browserErrors,
      httpErrors,
      issueId: String(issueStatus.id),
      issueTitle,
      issueUri: issueStatus.uri,
      remoteTicket,
      resolvedAccountId: String(resolvedAccount.id),
      serverErrors,
      trackerUrl: tracker,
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

/* end of unfathomably-vervis-workflow-browser.cjs */
