/*
 * Project: Unfathomably federation smoke tests
 * ------------------------------------------------------------
 *
 * File: unfathomably-owncast-workflow-browser.cjs
 *
 * Purpose:
 *
 *   Prove that a person can discover, play, and react to a stock Owncast
 *   broadcast through the current Unfathomably frontend.
 *
 * Responsibilities:
 *
 *   * authenticate the disposable browser as an ordinary local user
 *   * prove the remote player is dormant until Play here is selected
 *   * operate Owncast's official embedded player inside the Worlds card
 *   * Like the related local status through its visible status control
 *   * fail on browser, request, WebSocket, or backend server errors
 *
 * This file intentionally does NOT contain:
 *
 *   * direct federation or engagement API substitutions
 *   * Owncast administrator credentials
 *   * autoplay workarounds
 *   * production browser automation
 */

'use strict';

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.OWNCAST_TOKEN;
const title = process.env.OWNCAST_TITLE;
const statusId = process.env.OWNCAST_STATUS_ID;
const statusAcct = process.env.OWNCAST_STATUS_ACCT;
const expectedEmbedOrigin = process.env.OWNCAST_EMBED_ORIGIN;

const main = async () => {
  if (!site || !token || !title || !statusId || !statusAcct || !expectedEmbedOrigin) {
    throw new Error('Owncast browser workflow environment is incomplete');
  }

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
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, 'owncast');
  const concurrentErrors = [];
  const embedRequests = [];
  const recoverableErrors = [];
  const webSockets = [];
  page.on('request', (request) => {
    if (new URL(request.url()).pathname === '/embed/video') embedRequests.push(request.url());
  });
  page.on('websocket', socket => webSockets.push(socket.url()));

  try {
    await page.goto(`${site}/worlds/video?view=search`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.getByText('More ways to find things', { exact: true }).click();
    await page.getByRole('button', { name: 'Browse live streams' }).click();
    const heading = page.getByRole('heading', { level: 3, name: title, exact: true });
    await heading.waitFor({ timeout: 60000 });
    const card = heading.locator('xpath=ancestor::article[1]');
    if (await card.count() !== 1) throw new Error('Owncast stream was not rendered as one local article card');
    if (embedRequests.length !== 0 || await card.locator('iframe[title^="Live video:"]').count() !== 0) {
      throw new Error('Owncast player contacted the remote stream before Play here was selected');
    }
    audit.pass('discover-live-stream');

    const playHere = card.getByRole('button', { name: 'Play here' });
    await audit.requireVisibleControl('Play stream here', playHere);
    await audit.requireNaturalInstrument('live video player', playHere);
    const embedResponse = page.waitForResponse((response) => {
      const url = new URL(response.url());
      return url.origin === expectedEmbedOrigin
        && (url.pathname === '/embed/video' || url.pathname === '/embed/video/')
        && response.status() >= 200
        && response.status() < 300;
    }, { timeout: 30000 });
    await playHere.click();
    const response = await embedResponse;
    if (!response.ok()) throw new Error(`Owncast embedded player returned ${response.status()}`);

    const iframe = card.locator('iframe[title^="Live video:"]');
    await iframe.waitFor({ state: 'visible', timeout: 30000 });
    const embedUrl = new URL(await iframe.getAttribute('src'));
    if (embedUrl.origin !== expectedEmbedOrigin || embedUrl.pathname !== '/embed/video') {
      throw new Error(`Unexpected Owncast embedded player URL: ${embedUrl}`);
    }

    const playerFrame = page.frameLocator('iframe[title^="Live video:"]');
    const video = playerFrame.locator('video').first();
    await video.waitFor({ state: 'visible', timeout: 30000 });
    await audit.confirmNaturalInstrumentSurface('live video player', video);
    const playControl = playerFrame.locator('.vjs-big-play-button, button[title*="Play" i], button[aria-label*="Play" i]').first();
    if (await playControl.count() && await playControl.isVisible()) await playControl.click();
    else await video.click();
    const playbackStarted = await video.evaluate(async (element) => {
      if (!element.paused && !element.ended) return true;

      await element.play();
      if (!element.paused && !element.ended) return true;

      return new Promise((resolve) => {
        const timeout = window.setTimeout(() => resolve(false), 10000);
        element.addEventListener('playing', () => {
          window.clearTimeout(timeout);
          resolve(true);
        }, { once: true });
      });
    });
    if (!playbackStarted) throw new Error('Owncast player did not start after the visible Play action');
    await audit.directPass('play-in-local-player');

    await page.goto(`${site}/@${statusAcct}/posts/${statusId}`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    const like = page.getByRole('button', { name: 'Like', exact: true }).first();
    await like.waitFor({ state: 'visible', timeout: 60000 });
    await audit.requireVisibleControl('Like Owncast status', like);
    await audit.requireNaturalInstrument('live action bar', like);
    const favouritePath = `/api/v1/statuses/${statusId}/favourite`;
    const favouriteRoute = `**${favouritePath}`;
    let injectedFailure = false;
    await page.route(favouriteRoute, async (route) => {
      if (!injectedFailure && route.request().method() === 'POST') {
        injectedFailure = true;
        await route.fulfill({
          body: JSON.stringify({ error: 'This reaction changed elsewhere. Try again.' }),
          contentType: 'application/json',
          status: 409,
        });
        return;
      }

      await route.continue();
    });
    audit.allowConsoleErrorOnce(
      'Failed to load resource: the server responded with a status of 409 (Conflict)',
    );
    const failedLikeResponse = page.waitForResponse((response) => {
      const url = new URL(response.url());
      return url.pathname === favouritePath
        && response.request().method() === 'POST';
    }, { timeout: 30000 });
    await like.click();
    const failedLike = await failedLikeResponse;
    if (failedLike.status() !== 409) throw new Error(`Recoverable Owncast Like returned HTTP ${failedLike.status()}`);
    recoverableErrors.push(`${failedLike.status()} ${favouritePath}`);
    await page.getByRole('alert').filter({ hasText: 'reaction changed elsewhere' }).waitFor({ timeout: 30000 });
    await page.keyboard.press('Escape');
    await page.mouse.move(0, 0);
    await page.waitForTimeout(750);
    await like.waitFor({ state: 'visible', timeout: 30000 });
    await page.unroute(favouriteRoute);

    const concurrentPage = await context.newPage();
    concurrentPage.on('pageerror', error => concurrentErrors.push(String(error)));
    concurrentPage.on('console', (message) => {
      if (message.type() === 'error') concurrentErrors.push(message.text());
    });
    concurrentPage.on('websocket', socket => webSockets.push(socket.url()));
    await concurrentPage.goto(`${site}/@${statusAcct}/posts/${statusId}`, {
      waitUntil: 'domcontentloaded',
      timeout: 60000,
    });
    const concurrentLike = concurrentPage.getByRole('button', { name: 'Like', exact: true }).first();
    await concurrentLike.waitFor({ timeout: 60000 });

    let releaseFirstLike;
    let markFirstLikeHeld;
    let firstLikeWasHeld = false;
    const firstLikeHeld = new Promise(resolve => { markFirstLikeHeld = resolve; });
    const firstLikeRelease = new Promise(resolve => { releaseFirstLike = resolve; });
    await page.route(favouriteRoute, async (route) => {
      if (!firstLikeWasHeld && route.request().method() === 'POST') {
        firstLikeWasHeld = true;
        markFirstLikeHeld();
        await firstLikeRelease;
      }

      await route.continue();
    });

    const streamCheckpoint = audit.streamCheckpoint();
    await like.click();
    await firstLikeHeld;

    const concurrentLikeResponse = concurrentPage.waitForResponse((response) => (
      new URL(response.url()).pathname === favouritePath
        && response.request().method() === 'POST'
    ), { timeout: 30000 });
    await concurrentLike.click();
    const concurrentLiked = await concurrentLikeResponse;
    if (!concurrentLiked.ok()) throw new Error(`Simultaneous Owncast Like returned HTTP ${concurrentLiked.status()}`);
    await audit.requireStreamUpdate(streamCheckpoint, 'simultaneous Owncast reaction update');

    const firstLikeResponse = page.waitForResponse((response) => (
      new URL(response.url()).pathname === favouritePath
        && response.request().method() === 'POST'
    ), { timeout: 30000 });
    releaseFirstLike();
    const likedResponse = await firstLikeResponse;
    if (!likedResponse.ok()) throw new Error('Visible Owncast Like retry failed');
    await page.unroute(favouriteRoute);
    await concurrentPage.close();
    await audit.directPass('retry-reaction-after-visible-error');
    audit.pass('concurrent-reaction');

    const unlike = page.getByRole('button', { name: 'Unlike', exact: true }).first();
    await unlike.waitFor({ timeout: 30000 });
    const unlikeResponse = page.waitForResponse((response) => {
      const url = new URL(response.url());
      return url.pathname === `/api/v1/statuses/${statusId}/unfavourite`
        && response.request().method() === 'POST';
    }, { timeout: 30000 });
    await unlike.click();
    const unlikedResponse = await unlikeResponse;
    if (!unlikedResponse.ok()) throw new Error('Visible Owncast Unlike request failed');
    const unlikedStatus = await unlikedResponse.json();
    if (unlikedStatus.favourited !== false) {
      throw new Error('Visible Owncast Unlike did not return authoritative unliked state');
    }
    await audit.directPass('unreact-through-visible-status');

    const relikeResponse = page.waitForResponse((response) => {
      const url = new URL(response.url());
      return url.pathname === favouritePath
        && response.request().method() === 'POST';
    }, { timeout: 30000 });
    await like.click();
    const relikedResponse = await relikeResponse;
    if (!relikedResponse.ok()) throw new Error('Visible Owncast re-Like request failed');
    const relikedStatus = await relikedResponse.json();
    if (relikedStatus.favourited !== true) {
      throw new Error('Visible Owncast re-Like did not return authoritative liked state');
    }
    await audit.directPass('react-through-visible-status');

    audit.finish([
      'discover-live-stream',
      'play-in-local-player',
      'retry-reaction-after-visible-error',
      'concurrent-reaction',
      'react-through-visible-status',
      'unreact-through-visible-status',
    ]);
    process.stdout.write(JSON.stringify({ concurrentErrors, embedRequests, recoverableErrors, statusId, webSockets }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    console.error(JSON.stringify({ error: String(error), bodyText: bodyText.slice(0, 4000), url: page.url() }));
    throw error;
  } finally {
    await browser.close();
  }
};

main().catch((error) => {
  console.error(error);
  process.exit(1);
});

/* end of unfathomably-owncast-workflow-browser.cjs */
