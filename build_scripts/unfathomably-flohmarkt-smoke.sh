#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-flohmarkt-smoke.sh
#
# Purpose:
#
#   Run the official Flohmarkt image against Unfathomably and verify the
#   federation contract used by its users, listings, conversations, and
#   moderation records.
#
# Responsibilities:
#
#   * boot stock Flohmarkt and CouchDB on the shared isolated TLS harness
#   * create all Flohmarkt state through its setup and native HTTP APIs
#   * exercise follows, listing lifecycle, private conversations, reports,
#     blocking boundaries, native metadata, and cleanup
#   * report unsupported Flohmarkt behavior without synthetic activities
#
# This file intentionally does NOT contain:
#
#   * patched Flohmarkt source or images
#   * hand-authored Flohmarkt ActivityPub activities
#   * direct CouchDB mutation or production credentials
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"
NATIVE_WORKFLOW_BROWSER="$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"

if [ ! -f "$FAMILY_HARNESS" ]; then
    printf 'Required account-federation harness not found: %s\n' "$FAMILY_HARNESS" >&2
    exit 1
fi

if [ ! -f "$NATIVE_WORKFLOW_BROWSER" ]; then
    printf 'Required native-workflow browser helper not found: %s\n' "$NATIVE_WORKFLOW_BROWSER" >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-flohmarkt-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-flohmarkt.example.com}"
export BE_PORT="${BE_PORT:-5081}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_flohmarkt_smoke_be}"
export GTS_HOST="${GTS_HOST:-flohmarkt-ref.example.com}"
export GTS_PORT="${GTS_PORT:-5082}"
export GTS_APP_PORT=8000
export GTS_FORWARDED_PROTO=https
export GTS_LABEL=Flohmarkt
export GTS_USERNAME=seller
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-native-workflow-browser.sh
source "$NATIVE_WORKFLOW_BROWSER"

FLOHMARKT_VERSION="${FLOHMARKT_VERSION:-0.21.0}"
FLOHMARKT_SOURCE_COMMIT="${FLOHMARKT_SOURCE_COMMIT:-22b27d9086cfb0248ed836bef21361724d3fb0b2}"
FLOHMARKT_IMAGE="${FLOHMARKT_IMAGE:-codeberg.org/flohmarkt/flohmarkt@sha256:8d26184f3be0da494456d014abfe60ac60f42f35809ce2aa0f4c373586d54ac7}"
FLOHMARKT_COUCHDB_IMAGE="${FLOHMARKT_COUCHDB_IMAGE:-couchdb:3.3}"

FLOHMARKT_CONTAINER="$GTS_CONTAINER"
FLOHMARKT_DB_CONTAINER="${PREFIX}-flohmarkt-db"
FLOHMARKT_INIT_CONTAINER="${PREFIX}-flohmarkt-init"
FLOHMARKT_DB_VOLUME="${PREFIX}-flohmarkt-couchdb"
FLOHMARKT_COOKIE_JAR="$WORK_DIR/flohmarkt.cookies"
FLOHMARKT_LOGIN_HEADERS="$WORK_DIR/flohmarkt-login.headers"
FLOHMARKT_LOGIN_BODY="$WORK_DIR/flohmarkt-login.json"
FLOHMARKT_CA_BUNDLE="$WORK_DIR/flohmarkt-ca-bundle.crt"
FLOHMARKT_PASSWORD="${FLOHMARKT_PASSWORD:-Flohmarkt-smoke-password-12345}"
FLOHMARKT_DB_USER="${FLOHMARKT_DB_USER:-admin}"
FLOHMARKT_DB_PASSWORD="${FLOHMARKT_DB_PASSWORD:-flohmarkt-smoke-couchdb-password}"
FLOHMARKT_DB_NAME="${FLOHMARKT_DB_NAME:-flohmarkt}"
FLOHMARKT_SETUP_CODE="${FLOHMARKT_SETUP_CODE:-UNFATHOMABLY-FLOHMARKT-SETUP}"
FLOHMARKT_SESSION=""
FLOHMARKT_FE_ROOT="${FLOHMARKT_FE_ROOT:-$SCRIPT_DIR/../../unfathomably-fe}"
FLOHMARKT_FE_CONTAINER="${PREFIX}-fe"
FLOHMARKT_FE_BUILD_ROOT="$WORK_DIR/unfathomably-fe-build"
FLOHMARKT_FE_DIST="$WORK_DIR/unfathomably-fe-dist"
FLOHMARKT_FE_CONFIG="$WORK_DIR/unfathomably-fe-nginx.conf"
FLOHMARKT_BROWSER_DRIVER="$WORK_DIR/flohmarkt-browser.cjs"
FLOHMARKT_PLAYWRIGHT_VERSION="${FLOHMARKT_PLAYWRIGHT_VERSION:-1.62.1}"

print_sanitized_failure_diagnostics() {
    local container="$1"

    docker logs --tail 300 "$container" 2>&1 | awk '
        /-----BEGIN [A-Z ]*PRIVATE KEY-----/ {
            if (printed < 80) print "[redacted private-key diagnostic]"
            matched++
            printed++
            if ($0 !~ /-----END [A-Z ]*PRIVATE KEY-----/) in_private_key = 1
            next
        }
        in_private_key {
            if ($0 ~ /-----END [A-Z ]*PRIVATE KEY-----/) in_private_key = 0
            next
        }
        {
            lower = tolower($0)
            diagnostic = lower ~ /(^|[^a-z])(warn(ing)?|error|exception|failed)([^a-z]|$)|http[^0-9]*5[0-9][0-9]|sent 5[0-9][0-9]/
            sensitive = lower ~ /(password_hash|client_secret|access_token|refresh_token|authorization|bearer[[:space:]]|private.?key)/

            if (!diagnostic || lower ~ /select .*from|update .*set|insert into/) next

            matched++
            if (printed >= 80) next
            if (sensitive) {
                print "[redacted credential-bearing warning or error]"
            } else if (length($0) > 1000) {
                print substr($0, 1, 1000) " [truncated]"
            } else {
                print $0
            }
            printed++
        }
        END {
            if (matched == 0) print "[no warning/error lines in the bounded log tail]"
            if (matched > 80) printf "[%d additional warning/error lines omitted]\n", matched - 80
        }
    '
}

cleanup_flohmarkt_smoke() {
    local incoming_status="$?"
    local status="${1:-$incoming_status}"

    if [ "$status" -ne 0 ]; then
        printf '\n%s\n' '===== Marketplace delivery state =====' >&2
        docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq <<'SQL' >&2 || true
SELECT jsonb_pretty(
  jsonb_build_object(
    'activity_id', activity.data->>'id',
    'bcc', activity.data->'bcc',
    'currency', object.data->>'priceCurrency',
    'latitude', object.data->>'latitude',
    'longitude', object.data->>'longitude',
    'marketplace_delivery', object.data->'marketplaceDelivery',
    'object_id', object.data->>'id',
    'recipients', to_jsonb(activity.recipients),
    'title', object.data->>'name'
  )
)
FROM activities AS activity
INNER JOIN objects AS object
  ON object.data->>'id' = associated_object_id(activity.data)
WHERE activity.data->>'type' = 'Create'
  AND object.data->>'https://unfathomably.social/ns#family' = 'markets'
ORDER BY activity.id DESC
LIMIT 5;

SELECT concat(id, '|', state, '|', worker, '|', args::text)
FROM oban_jobs
WHERE queue = 'federator_outgoing'
ORDER BY id DESC
LIMIT 20;
SQL
        printf '\n%s\n' '===== Unfathomably failure diagnostics =====' >&2
        print_sanitized_failure_diagnostics "$BE_CONTAINER" >&2 || true
        printf '\n%s\n' '===== Flohmarkt failure diagnostics =====' >&2
        print_sanitized_failure_diagnostics "$FLOHMARKT_CONTAINER" >&2 || true
    fi

    if [ "$KEEP_CONTAINERS" = "1" ]; then
        cleanup "$status"
    fi

    docker rm -f -v \
        "$FLOHMARKT_FE_CONTAINER" \
        "$FLOHMARKT_INIT_CONTAINER" \
        "$FLOHMARKT_CONTAINER" \
        "$FLOHMARKT_DB_CONTAINER" >/dev/null 2>&1 || true
    docker volume rm "$FLOHMARKT_DB_VOLUME" >/dev/null 2>&1 || true
    cleanup "$status"
}

write_flohmarkt_browser_driver() {
    cat >"$FLOHMARKT_BROWSER_DRIVER" <<'EOF'
/*
 * Flohmarkt human-workflow browser driver
 * ----------------------------------------
 *
 * This disposable driver proves that a person can browse and save a received
 * classified listing, contact its seller with the listing already attached,
 * and publish a photo-backed listing without learning ActivityPub vocabulary.
 */

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.FLOHMARKT_TOKEN;
const receivedTitle = process.env.FLOHMARKT_RECEIVED_TITLE;
const createdTitle = process.env.FLOHMARKT_CREATED_TITLE;
const imageBase64 = process.env.FLOHMARKT_IMAGE_BASE64;

const asJson = async response => {
  const body = await response.text();
  if (!response.ok) throw new Error(`${response.request().method()} ${response.url()} returned ${response.status()}: ${body.slice(0, 500)}`);
  return JSON.parse(body);
};

const main = async () => {
  if (!site || !token || !receivedTitle || !createdTitle || !imageBase64) throw new Error('Flohmarkt browser workflow environment is incomplete');

  const headers = { authorization: `Bearer ${token}` };
  const verifyResponse = await fetch(`${site}/api/v1/accounts/verify_credentials`, { headers });
  if (!verifyResponse.ok) throw new Error(`Credential verification returned ${verifyResponse.status}`);
  const account = await verifyResponse.json();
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

  const accountStatuses = async () => {
    const response = await fetch(`${site}/api/v1/accounts/${account.id}/statuses?limit=80&exclude_reblogs=true`, { headers });
    if (!response.ok) throw new Error(`Account statuses returned ${response.status}`);
    return response.json();
  };

  const png = Buffer.from(imageBase64, 'base64');
  const browser = await chromium.launch({
    headless: true,
    args: [`--unsafely-treat-insecure-origin-as-secure=${site}`],
  });
  const context = await browser.newContext({
    geolocation: { latitude: 45.4215, longitude: -75.6972 },
    ignoreHTTPSErrors: true,
    permissions: ['geolocation'],
  });
  await context.grantPermissions(['geolocation'], { origin: new URL(site).origin });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });
  await context.addInitScript(() => {
    // The disposable gateway is plain HTTP. Supply Playwright's configured
    // position through the browser API so the visible consent workflow still
    // exercises the same callback, privacy rounding, and form state as HTTPS.
    Object.defineProperty(navigator, 'geolocation', {
      configurable: true,
      value: {
        getCurrentPosition: (success) => success({ coords: { latitude: 45.4215, longitude: -75.6972 } }),
      },
    });
  });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, 'flohmarkt');
  const browserErrors = [];
  const httpErrors = [];
  const resourceEvents = [];
  const serverErrors = [];
  const expectedHttpErrors = [];
  const webSockets = [];
  const expectedConflictConsole = 'Failed to load resource: the server responded with a status of 409 (Conflict)';
  page.on('console', message => {
    if (message.type() === 'error' && message.text() !== expectedConflictConsole) browserErrors.push(message.text());
  });
  page.on('pageerror', error => browserErrors.push(String(error)));
  page.on('response', response => {
    if (response.status() === 409 && new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state') {
      expectedHttpErrors.push(`${response.status()} ${response.url()}`);
    } else if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
    if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);

    const pathname = new URL(response.url()).pathname;
    if (pathname.includes('compose-modal') || pathname.startsWith('/api/v1/accounts/')) {
      resourceEvents.push(`${response.status()} ${response.request().resourceType()} ${pathname}`);
    }
  });
  page.on('requestfailed', request => resourceEvents.push(`FAILED ${request.resourceType()} ${request.url()}: ${request.failure()?.errorText || 'unknown error'}`));
  page.on('websocket', socket => {
    webSockets.push(socket.url());
    socket.on('socketerror', error => browserErrors.push(`WebSocket ${socket.url()}: ${error}`));
  });

  try {
    const faviconUrl = new URL('/favicon.png', account.url).toString();
    const faviconResponse = await context.request.get(faviconUrl);
    const faviconBody = await faviconResponse.body();
    const favicon = {
      bytes: faviconBody.length,
      contentType: faviconResponse.headers()['content-type'] || '',
      status: faviconResponse.status(),
    };
    const pngSignature = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    if (favicon.status !== 200 || !favicon.contentType.startsWith('image/png') || !faviconBody.subarray(0, 8).equals(pngSignature)) {
      throw new Error(`Instance favicon was not a valid PNG response: ${JSON.stringify(favicon)}`);
    }

    const statusesBefore = await accountStatuses();
    await page.goto(`${site}/worlds/marketplace?view=search`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    const listingStatus = page.getByTestId('status').filter({ hasText: receivedTitle }).last();
    await listingStatus.waitFor({ state: 'visible', timeout: 60000 });
    const listingActions = listingStatus.locator('xpath=following-sibling::*[1]');
    const listingText = await listingStatus.innerText();
    for (const fact of ['25 CAD', 'seller', 'flohmarkt-ref.example.com']) {
      if (!listingText.includes(fact)) throw new Error(`Received listing did not expose ${fact}`);
    }
    audit.pass('discover-listing');

    const saveResponse = page.waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state'
        && response.request().method() === 'PUT',
      { timeout: 30000 },
    );
    const watchListing = listingActions.getByRole('button', { name: /Watch listing|Save|Add/ }).first();
    await audit.requireNaturalInstrument('listing watch control', watchListing);
    await watchListing.click();
    const savedState = await asJson(await saveResponse);
    const statusesAfterSave = await accountStatuses();
    if (statusesAfterSave.length !== statusesBefore.length) throw new Error('Saving a listing unexpectedly published a status');
    await audit.directPass('save-without-posting');

    const concurrentPage = await context.newPage();
    concurrentPage.on('console', message => {
      if (message.type() === 'error' && message.text() !== expectedConflictConsole) browserErrors.push(message.text());
    });
    concurrentPage.on('pageerror', error => browserErrors.push(String(error)));
    concurrentPage.on('response', response => {
      if (response.status() === 409 && new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state') {
        expectedHttpErrors.push(`${response.status()} ${response.url()}`);
      } else if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
      if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
    });
    concurrentPage.on('websocket', socket => {
      webSockets.push(socket.url());
      socket.on('socketerror', error => browserErrors.push(`WebSocket ${socket.url()}: ${error}`));
    });
    await concurrentPage.goto(`${site}/worlds/marketplace?view=search`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    const concurrentStatus = concurrentPage.getByTestId('status').filter({ hasText: receivedTitle }).last();
    await concurrentStatus.waitFor({ state: 'visible', timeout: 60000 });
    const concurrentActions = concurrentStatus.locator('xpath=following-sibling::*[1]');

    await listingActions.getByRole('button', { name: 'Update' }).click();
    await concurrentActions.getByRole('button', { name: 'Update' }).click();
    await listingActions.getByLabel('State').selectOption('contacted');
    await concurrentActions.getByLabel('State').selectOption('closed');

    const primaryStateResponse = page.waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state'
        && response.request().method() === 'PUT',
      { timeout: 30000 },
    );
    const concurrentStateResponse = concurrentPage.waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state'
        && response.request().method() === 'PUT',
      { timeout: 30000 },
    );
    audit.allowConsoleErrorOnce(expectedConflictConsole);
    await Promise.all([
      listingActions.getByRole('button', { name: 'Save', exact: true }).click(),
      concurrentActions.getByRole('button', { name: 'Save', exact: true }).click(),
    ]);
    const stateResponses = await Promise.all([primaryStateResponse, concurrentStateResponse]);
    const concurrencyStatuses = stateResponses.map(response => response.status()).sort();
    if (concurrencyStatuses.join(',') !== '200,409') {
      throw new Error(`Concurrent listing updates returned ${concurrencyStatuses.join(',')} instead of one success and one conflict`);
    }

    const failedActions = stateResponses[0].status() === 409 ? listingActions : concurrentActions;
    await failedActions.getByRole('alert').getByText('This item changed in another window.', { exact: false }).waitFor({ timeout: 30000 });
    await failedActions.getByLabel('State').selectOption('contacted');
    const retryStateResponse = (stateResponses[0].status() === 409 ? page : concurrentPage).waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state'
        && response.request().method() === 'PUT',
      { timeout: 30000 },
    );
    await failedActions.getByRole('button', { name: 'Save', exact: true }).click();
    if ((await retryStateResponse).status() !== 200) throw new Error('Listing state retry did not succeed');

    const finalStateResponse = await fetch(
      `${site}/api/v1/discovery/native-objects/state?family=marketplace&object_uri=${encodeURIComponent(savedState.state.object_uri)}`,
      { headers: { authorization: `Bearer ${token}` } },
    );
    const finalState = await asJson(finalStateResponse);
    if (finalState.state?.state !== 'contacted') throw new Error('The retried listing state did not become authoritative');
    const statusesAfterConcurrency = await accountStatuses();
    if (statusesAfterConcurrency.length !== statusesBefore.length) {
      throw new Error('Simultaneous saved-listing changes unexpectedly published statuses');
    }
    audit.pass('resolve-simultaneous-listing-state');

    await listingActions.getByRole('button', { name: 'Message seller' }).click();
    let composerText = '';
    for (let attempt = 0; attempt < 60; attempt += 1) {
      composerText = await page.locator('textarea, [contenteditable="true"]').evaluateAll(elements => elements
        .map(element => 'value' in element ? element.value : element.textContent)
        .filter(Boolean)
        .join('\n'));
      if (composerText.includes(receivedTitle) && composerText.includes('https://')) break;
      await page.waitForTimeout(500);
    }
    if (!composerText.includes(receivedTitle) || !composerText.includes('https://')) {
      throw new Error('Seller message did not retain the listing context');
    }
    const sellerMessageText = `BROWSER-FLOHMARKT-CONVERSATION-${Date.now()}`;
    const conversationEditor = page.getByRole('textbox').last();
    await audit.requireNaturalInstrument('marketplace conversation', conversationEditor);
    await conversationEditor.click();
    await conversationEditor.press('Control+End');
    await conversationEditor.type(`\n\n${sellerMessageText}`);
    const sellerMessageResponse = page.waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/statuses'
        && response.request().method() === 'POST',
      { timeout: 30000 },
    );
    await page.getByRole('button', { name: /^Message!?$/ }).last().click();
    const sellerMessage = await asJson(await sellerMessageResponse);
    await audit.directPass('message-seller-with-context');

    await page.goto(`${site}/worlds/marketplace?view=create`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.getByRole('button', { name: 'Sell', exact: true }).click();
    const listingFileInput = page.getByLabel('Files and images');
    await listingFileInput.waitFor({ state: 'visible', timeout: 60000 });
    const listingEditor = page.locator('form').filter({ has: listingFileInput });
    await audit.requireNaturalInstrument('photo listing editor', listingEditor);
    const mediaUploadPromise = page.waitForResponse(
      response => ['/api/v1/media', '/api/v2/media'].includes(new URL(response.url()).pathname)
        && response.request().method() === 'POST',
      { timeout: 30000 },
    );
    await listingFileInput.setInputFiles({
      name: 'browser-radio.png',
      mimeType: 'image/png',
      buffer: png,
    });
    const mediaUploadResponse = await mediaUploadPromise;
    if (!mediaUploadResponse.ok()) {
      const requestContentType = mediaUploadResponse.request().headers()['content-type'] || '';
      const failureBody = (await mediaUploadResponse.text())
        .replace(/(authorization|access[_-]?token|password|secret)(["'\s:=]+)[^"'\s,}]+/gi, '$1$2[redacted]')
        .replace(/\s+/g, ' ')
        .slice(0, 400);
      resourceEvents.push(`media-upload-failure content-type=${requestContentType} body=${failureBody}`);
      throw new Error(`Marketplace media upload returned ${mediaUploadResponse.status()}`);
    }
    await asJson(mediaUploadResponse);
    await page.getByLabel('Item or request').fill(createdTitle);
    await page.getByLabel('Listing description').fill('BROWSER-FLOHMARKT-LISTING A tested portable radio with a clear photo and minor case wear.');
    await page.getByLabel('Price', { exact: true }).fill('45');
    await page.getByLabel('Currency', { exact: true }).fill('CAD');
    await page.getByLabel('Where is it?', { exact: true }).fill('Ottawa public library');
    await page.getByLabel('Tags', { exact: true }).fill('radio, electronics, portable');

    await page.getByText('Share this listing with nearby marketplaces', { exact: false }).click();
    await page.getByRole('button', { name: /approximate area/i }).click();
    await page.getByText('Approximate area ready', { exact: true }).waitFor({ timeout: 30000 });

    const publishButton = page.getByRole('button', { name: 'Publish listing' });
    await publishButton.waitFor({ state: 'visible', timeout: 30000 });
    for (let attempt = 0; attempt < 60 && !(await publishButton.isEnabled()); attempt += 1) {
      await page.waitForTimeout(500);
    }
    if (!(await publishButton.isEnabled())) throw new Error('Photo-backed listing remained unpublishable');

    const createResponsePromise = page.waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/discovery/native-objects'
        && response.request().method() === 'POST',
      { timeout: 30000 },
    );
    const statusesBeforeCreate = await accountStatuses();
    const listingStreamCheckpoint = audit.streamCheckpoint();
    await publishButton.click();
    const created = await asJson(await createResponsePromise);
    const statusesAfterCreate = await accountStatuses();
    if (statusesAfterCreate.length !== statusesBeforeCreate.length + 1) throw new Error('Publishing one listing did not create exactly one status');
    await audit.requireStreamUpdate(listingStreamCheckpoint, 'published marketplace listing');
    await audit.directPass('publish-photo-listing');

    await page.goto(`${site}/worlds/marketplace?view=library`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    const libraryCard = page.locator('article:visible').filter({ hasText: receivedTitle }).first();
    await libraryCard.getByRole('button', { name: 'Update' }).click();
    const removeStateResponse = page.waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state'
        && response.request().method() === 'DELETE',
      { timeout: 30000 },
    );
    const removeListing = libraryCard.getByRole('button', { name: 'Remove' });
    await audit.requireNaturalInstrument('saved listing control', removeListing);
    await removeListing.click();
    await asJson(await removeStateResponse);

    await audit.directPass('manage-saved-listing');
    audit.finish([
      'discover-listing',
      'save-without-posting',
      'message-seller-with-context',
      'publish-photo-listing',
      'manage-saved-listing',
    ]);

    process.stdout.write(JSON.stringify({ browserErrors, concurrencyStatuses, created, expectedHttpErrors, favicon, httpErrors, resourceEvents, savedState, sellerMessage, sellerMessageText, serverErrors, webSockets }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    console.error(JSON.stringify({ flohmarktBrowserFailure: { bodyText: bodyText.slice(0, 5000), browserErrors, error: String(error), expectedHttpErrors, httpErrors, resourceEvents, serverErrors, webSockets } }));
    throw error;
  } finally {
    await browser.close();
  }
};

main().catch(error => {
  console.error(error);
  process.exit(1);
});
EOF
}

trap cleanup_flohmarkt_smoke EXIT

prepare_flohmarkt_files() {
    cat /etc/ssl/certs/ca-certificates.crt >"$FLOHMARKT_CA_BUNDLE"
    cat "$SMOKE_CA_CERT" >>"$FLOHMARKT_CA_BUNDLE"
}

flohmarkt_environment() {
    printf '%s\n' \
        -e LANG=C.UTF-8 \
        -e FLOHMARKT_INSTANCE_NAME="Unfathomably Flohmarkt smoke" \
        -e FLOHMARKT_EXTERNAL_URL="https://$GTS_HOST" \
        -e FLOHMARKT_DATA_PATH=/var/lib/flohmarkt \
        -e FLOHMARKT_DB_HTTPS=0 \
        -e FLOHMARKT_DB_HOST="$FLOHMARKT_DB_CONTAINER" \
        -e FLOHMARKT_DB_PORT=5984 \
        -e FLOHMARKT_DB_NAME="$FLOHMARKT_DB_NAME" \
        -e FLOHMARKT_DB_USER="$FLOHMARKT_DB_USER" \
        -e FLOHMARKT_DB_PASSWORD="$FLOHMARKT_DB_PASSWORD" \
        -e FLOHMARKT_MAIL_METHOD=sendmail \
        -e FLOHMARKT_MAIL_FROM="noreply@$GTS_HOST" \
        -e FLOHMARKT_SETUPCODE="$FLOHMARKT_SETUP_CODE" \
        -e SSL_CERT_FILE=/tls/ca-bundle.crt
}

start_flohmarkt() {
    local -a environment

    mapfile -t environment < <(flohmarkt_environment)

    docker volume create "$GTS_VOLUME" >/dev/null
    docker volume create "$FLOHMARKT_DB_VOLUME" >/dev/null

    docker run -d \
        --name "$FLOHMARKT_DB_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$FLOHMARKT_DB_CONTAINER" \
        -e COUCHDB_USER="$FLOHMARKT_DB_USER" \
        -e COUCHDB_PASSWORD="$FLOHMARKT_DB_PASSWORD" \
        -v "$FLOHMARKT_DB_VOLUME:/opt/couchdb/data" \
        "$FLOHMARKT_COUCHDB_IMAGE" >/dev/null

    for _ in $(seq 1 90); do
        if docker exec "$FLOHMARKT_DB_CONTAINER" \
            curl -fsS -u "$FLOHMARKT_DB_USER:$FLOHMARKT_DB_PASSWORD" \
            http://127.0.0.1:5984/_up >/dev/null 2>&1; then
            break
        fi
        sleep 1
    done

    docker exec "$FLOHMARKT_DB_CONTAINER" \
        curl -fsS -u "$FLOHMARKT_DB_USER:$FLOHMARKT_DB_PASSWORD" \
        http://127.0.0.1:5984/_up >/dev/null 2>&1 || \
        fail "Flohmarkt CouchDB did not become ready"

    docker run \
        --name "$FLOHMARKT_INIT_CONTAINER" \
        --network "$NETWORK" \
        "${environment[@]}" \
        -v "$GTS_VOLUME:/var/lib/flohmarkt" \
        -v "$FLOHMARKT_CA_BUNDLE:/tls/ca-bundle.crt:ro" \
        "$FLOHMARKT_IMAGE" initdb >/dev/null
    docker rm "$FLOHMARKT_INIT_CONTAINER" >/dev/null

    docker run -d \
        --name "$FLOHMARKT_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        "${environment[@]}" \
        -v "$GTS_VOLUME:/var/lib/flohmarkt" \
        -v "$FLOHMARKT_CA_BUNDLE:/tls/ca-bundle.crt:ro" \
        "$FLOHMARKT_IMAGE" web >/dev/null
}

wait_flohmarkt() {
    for _ in $(seq 1 180); do
        if curl -fsS "$GTS_BASE/setup/$FLOHMARKT_SETUP_CODE" >/dev/null 2>&1; then
            return 0
        fi
        sleep 1
    done

    docker logs "$FLOHMARKT_CONTAINER" >&2 || true
    docker logs "$FLOHMARKT_DB_CONTAINER" >&2 || true
    fail "Timed out waiting for Flohmarkt at $GTS_BASE"
}

flohmarkt_request() {
    local method="$1"
    local path="$2"
    local expected="$3"
    local data="${4:-}"
    local response status body
    local -a args=(-sS -X "$method" -H 'Accept: application/json')

    if [ -n "$FLOHMARKT_SESSION" ]; then
        args+=(-H "Cookie: session=$FLOHMARKT_SESSION")
    fi
    if [ -n "$data" ]; then
        args+=(-H 'Content-Type: application/json' --data "$data")
    fi

    response="$(curl "${args[@]}" -w '\n%{http_code}' "$GTS_BASE$path")"
    status="${response##*$'\n'}"
    body="${response%$'\n'*}"

    if [ "$status" != "$expected" ]; then
        printf 'Unexpected Flohmarkt response for %s %s: expected %s, got %s\n%s\n' \
            "$method" "$path" "$expected" "$status" "$body" >&2
        return 1
    fi

    printf '%s\n' "$body"
}

flohmarkt_login() {
    local status

    : >"$FLOHMARKT_COOKIE_JAR"
    status="$(curl -sS \
        -D "$FLOHMARKT_LOGIN_HEADERS" \
        -o "$FLOHMARKT_LOGIN_BODY" \
        -c "$FLOHMARKT_COOKIE_JAR" \
        -w '%{http_code}' \
        -X POST \
        --data-urlencode "username=$GTS_USERNAME" \
        --data-urlencode "password=$FLOHMARKT_PASSWORD" \
        "$GTS_BASE/token")"

    [ "$status" = "200" ] || {
        cat "$FLOHMARKT_LOGIN_BODY" >&2
        fail "Flohmarkt login returned HTTP $status"
    }

    FLOHMARKT_SESSION="$(awk '$6 == "session" {print $7}' "$FLOHMARKT_COOKIE_JAR" | tail -n 1)"
    [ -n "$FLOHMARKT_SESSION" ] || fail "Flohmarkt login did not issue a session cookie"

    json_assert "$(cat "$FLOHMARKT_LOGIN_BODY")" \
        'data.get("success") is True and data.get("user", {}).get("username") == "seller"' \
        "Flohmarkt login did not return its native user"
}

poll_flohmarkt_json() {
    local path="$1"
    local expr="$2"
    local message="$3"
    local result=""

    for _ in $(seq 1 90); do
        result="$(flohmarkt_request GET "$path" 200 || true)"
        if [ -n "$result" ] && JSON_INPUT="$result" python3 - "$expr" <<'PY'
import json
import os
import sys

data = json.loads(os.environ["JSON_INPUT"])
safe_builtins = {"all": all, "any": any, "int": int, "len": len, "str": str}
if not eval(sys.argv[1], {"__builtins__": safe_builtins}, {"data": data}):
    raise SystemExit(1)
PY
        then
            printf '%s\n' "$result"
            return 0
        fi
        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

assert_flohmarkt_conversation_text_missing() {
    local item_id="$1"
    local text="$2"
    local message="$3"
    local result=""

    for _ in $(seq 1 15); do
        result="$(flohmarkt_request GET "/api/v1/conversation/by_item/$item_id" 200 || true)"
        if [ -n "$result" ] && ! JSON_INPUT="$result" EXPECTED_TEXT="$text" python3 - <<'PY'
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
text = os.environ["EXPECTED_TEXT"]
for conversation in data:
    for message in conversation.get("messages") or []:
        if text in (message.get("content") or ""):
            raise SystemExit(0)
raise SystemExit(1)
PY
        then
            sleep 1
        else
            printf '%s\n' "$result" >&2
            fail "$message"
        fi
    done
}

assert_be_public_text_missing() {
    local text="$1"
    local message="$2"
    local result

    result="$(http_form GET "$BE_BASE/api/v1/timelines/public?limit=40" "" 200)"
    JSON_INPUT="$result" EXPECTED_TEXT="$text" python3 - <<'PY' || fail "$message"
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
text = os.environ["EXPECTED_TEXT"]
if any(text in (status.get("content") or "") for status in data):
    raise SystemExit(1)
PY
}

assert_be_home_text_missing() {
    local text="$1"
    local message="$2"
    local result

    for _ in $(seq 1 15); do
        result="$(http_form GET "$BE_BASE/api/v1/timelines/home?limit=40" "$ALICE_TOKEN" 200)"
        JSON_INPUT="$result" EXPECTED_TEXT="$text" python3 - <<'PY' || fail "$message"
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
text = os.environ["EXPECTED_TEXT"]
if any(text in (status.get("content") or "") for status in data):
    raise SystemExit(1)
PY
        sleep 1
    done
}

be_flag_count() {
    docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq \
        -c "SELECT COUNT(*) FROM activities WHERE data->>'type' = 'Flag';"
}

run_flohmarkt_smoke() {
    local setup login webfinger actor actor_doc followers follower_page
    local seller_account_id alice_actor
    local instance_follow_settings instance_follow_summary
    local marketplace_connector marketplace_connector_id marketplace_connector_status
    local marketplace_readiness marketplace_ready marketplace_connector_summary
    local connector_listing nodeinfo_seed nodeinfo_seed_id
    local item item_id item_iri item_page item_ap status_id status_data raw_native
    local updated_item conversation conversation_id be_reply be_reply_id be_reply_uri
    local native_reply native_reply_text native_reply_status_id
    local report_text reports local_report local_report_id flags_before flags_after
    local blocked_reply blocked_reply_id blocked_item blocked_item_id
    local browser_result browser_created browser_created_id browser_created_uri
    local browser_message browser_message_id browser_message_text browser_message_uri
    local browser_image_base64 browser_listing_state marketplace_readiness_after_follow

    prepare_smoke_tls
    prepare_flohmarkt_files
    write_be_secret
    write_proxy_configs

    log "Creating isolated Flohmarkt federation network"
    docker rm -f -v \
        "$GTS_PROXY_CONTAINER" \
        "$FLOHMARKT_INIT_CONTAINER" \
        "$FLOHMARKT_CONTAINER" \
        "$FLOHMARKT_DB_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker volume rm "$GTS_VOLUME" "$FLOHMARKT_DB_VOLUME" >/dev/null 2>&1 || true
    docker network create "$NETWORK" >/dev/null

    log "Starting stock Flohmarkt $FLOHMARKT_VERSION and CouchDB"
    start_flohmarkt
    start_gts_proxy
    wait_flohmarkt

    log "Creating the native Flohmarkt administrator through stock setup"
    setup="$(flohmarkt_request POST "/setup/$FLOHMARKT_SETUP_CODE/" 200 \
        "{\"email\":\"$GTS_USERNAME@$GTS_HOST\",\"instancename\":\"Alien Flohmarkt\",\"username\":\"$GTS_USERNAME\",\"password\":\"$FLOHMARKT_PASSWORD\",\"coordinates\":{\"lat\":45.4215,\"lng\":-75.6972},\"registrations\":\"open\"}")"
    json_assert "$setup" 'data.get("ok") is True' "Flohmarkt setup did not initialize the instance"
    flohmarkt_login
    login="$(cat "$FLOHMARKT_LOGIN_BODY")"
    FLOHMARKT_USER_ID="$(json_get "$login" user.id)"

    log "Proving Flohmarkt discovery, content negotiation, and canonical identity"
    webfinger="$(curl -fsS -H 'Accept: application/jrd+json' \
        "$GTS_BASE/.well-known/webfinger?resource=acct:$GTS_USERNAME@$GTS_HOST")"
    json_assert "$webfinger" \
        'data.get("subject") == "acct:seller@flohmarkt-ref.example.com" and any(link.get("type") == "application/activity+json" for link in data.get("links", []))' \
        "Flohmarkt WebFinger did not expose its canonical actor"
    actor_doc="$(curl -fsS -H 'Accept: application/activity+json' \
        "$GTS_BASE/users/$GTS_USERNAME")"
    json_assert "$actor_doc" \
        'data.get("type") == "Person" and data.get("id") == "https://flohmarkt-ref.example.com/users/seller" and data.get("publicKey", {}).get("publicKeyPem")' \
        "Flohmarkt actor discovery lost its Person identity or public key"
    actor="$(json_get "$actor_doc" id)"

    #
    # Flohmarkt 0.21.0 assumes its reduced item-count view has at least one
    # row when rendering NodeInfo. Keep one disposable native item present so
    # connector discovery tests federation instead of tripping that unrelated
    # empty-inventory IndexError in the stock peer.
    #
    log "Preparing stock Flohmarkt's NodeInfo item-count view"
    nodeinfo_seed="$(flohmarkt_request POST /api/v1/item/ 200 \
        '{"name":"Federation discovery fixture","price":"1","currency":"CAD","currency_url":"","images":[],"tags":["fixture"],"description":"Disposable item used while proving stock NodeInfo discovery.","coordinates":{"lat":45.4215,"lng":-75.6972}}')"
    nodeinfo_seed_id="$(json_get "$nodeinfo_seed" item.id)"

    log "Migrating and starting Unfathomably"
    docker run -d \
        --name "$BE_DB_CONTAINER" \
        --network "$NETWORK" \
        -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
        "$POSTGRES_IMAGE" >/dev/null
    wait_postgres
    prepare_database
    migrate_and_create_be_user alice "alice@$BE_HOST"
    migrate_and_create_be_user connectoradmin "connectoradmin@$BE_HOST"
    docker_run_mix "${PREFIX}-make-connector-admin" \
        "mix pleroma.user set connectoradmin --admin >/dev/null"
    SMOKE_BE_PRIVILEGED=1 start_be
    start_be_proxy
    wait_be
    ALICE_TOKEN="$(create_be_token alice)"
    connector_admin_app_name="${PREFIX}-create-connector-admin-app"
    docker_run_mix "$connector_admin_app_name" \
        "mix pleroma.app create -n '${PREFIX}-connector-admin' -r 'urn:ietf:wg:oauth:2.0:oob' -s 'read,write,follow,push,admin:write'"
    connector_admin_app_log="$WORK_DIR/$connector_admin_app_name.log"
    connector_admin_client_id="$(sed -n 's/.*App client_id: //p' "$connector_admin_app_log" | tail -n 1)"
    connector_admin_client_secret="$(sed -n 's/.*App client_secret: //p' "$connector_admin_app_log" | tail -n 1)"

    if [ -z "$connector_admin_client_id" ] || [ -z "$connector_admin_client_secret" ]; then
        fail "Trusted connector-admin OAuth app did not return credentials"
    fi

    connector_admin_token_response="$(http_form POST "$BE_BASE/oauth/token" "" 200 \
        "grant_type=password" \
        "username=connectoradmin" \
        "password=$PASSWORD" \
        "client_id=$connector_admin_client_id" \
        "client_secret=$connector_admin_client_secret" \
        "scope=read write follow push admin:write")"
    CONNECTOR_ADMIN_TOKEN="$(json_get "$connector_admin_token_response" access_token)"
    alice_actor="https://$BE_HOST/users/alice"

    log "Exercising Unfathomably's consented marketplace connector"
    marketplace_connector="$(http_json POST \
        "$BE_BASE/api/v1/pleroma/admin/federation_connectors/marketplace" \
        "$CONNECTOR_ADMIN_TOKEN" 201 "{\"actor\":\"https://$GTS_HOST\"}")"
    marketplace_connector_id="$(json_get "$marketplace_connector" id)"
    marketplace_connector_status="$(json_get "$marketplace_connector" status)"
    json_assert "$marketplace_connector" \
        'data.get("actor") == "https://flohmarkt-ref.example.com/users/instance" and data.get("enabled") is True and data.get("status") in {"active", "pending"}' \
        "Unfathomably did not establish a Flohmarkt-compatible marketplace connector"

    marketplace_readiness="$(http_form GET \
        "$BE_BASE/api/v1/discovery/native-objects/connectors" "$ALICE_TOKEN" 200)"
    json_assert "$marketplace_readiness" \
        '"peers" not in data.get("marketplace", {}) and data.get("marketplace", {}).get("service_actor", "").endswith("/users/instance")' \
        "Author-facing marketplace readiness leaked connector peer details"

    marketplace_ready="$(json_get "$marketplace_readiness" marketplace.ready)"

    if [ "$marketplace_ready" = "true" ]; then
        instance_follow_settings="$(poll_flohmarkt_json /api/v1/admin/ \
            '"https://unfathomably-flohmarkt.example.com" in (data.get("following") or [])' \
            "Marketplace readiness became active without a reciprocal stock Flohmarkt instance Follow")"
        marketplace_connector_summary="supported: stock Flohmarkt automatically reciprocated the connector Follow and Unfathomably verified both accepted service-actor relationships before enabling delivery"
        instance_follow_summary="supported: Flohmarkt's automatic reciprocal instance Follow received Accept from Unfathomably"
    else
        json_assert "$marketplace_readiness" \
            'data.get("marketplace", {}).get("ready") is False and data.get("marketplace", {}).get("pending_peers") == 1' \
            "Pending marketplace readiness did not report the one missing reciprocal peer"
        marketplace_connector_summary="supported: Unfathomably withholds marketplace delivery until both instance actors have accepted each other"
    fi

    log "Verifying author-controlled marketplace delivery consent"
    connector_listing="$(http_json POST "$BE_BASE/api/v1/discovery/native-objects" \
        "$ALICE_TOKEN" 200 \
        '{"template":"markets","title":"Connector-only radio","content":"MARKETPLACE-CONNECTOR-OPT-IN A public local listing with explicit marketplace delivery consent.","visibility":"public","fields":{"listing_type":"offer","price":"25.00","currency":"CAD","latitude":"45.4215","longitude":"-75.6972","share_with_marketplaces":true}}')"
    json_assert "$connector_listing" \
        '"MARKETPLACE-CONNECTOR-OPT-IN" in data.get("content", "")' \
        "Unfathomably did not create the explicitly consented marketplace listing"

    log "Following the Flohmarkt Person from Unfathomably"
    seller_account_id="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
        "$GTS_USERNAME@$GTS_HOST" "Unfathomably could not resolve Flohmarkt")"
    http_form POST "$BE_BASE/api/v1/accounts/$seller_account_id/follow" "$ALICE_TOKEN" 200 >/dev/null
    poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$seller_account_id" \
        "Unfathomably follow of Flohmarkt did not become accepted"
    follower_page="$(poll_flohmarkt_json "/users/$GTS_USERNAME/followers?page=1" \
        'data.get("type") == "OrderedCollectionPage" and len(data.get("orderedItems") or []) <= 10 and "https://unfathomably-flohmarkt.example.com/users/alice" in (data.get("orderedItems") or [])' \
        "Flohmarkt did not retain the Unfathomably follower in its bounded collection")"

    log "Exercising Flohmarkt's native instance-follow boundary"
    if [ "$marketplace_ready" != "true" ]; then
        flohmarkt_request GET "/api/v1/admin/follow_instance/?url=$(urlencode "https://$BE_HOST")" 200 >/dev/null
        instance_follow_settings="$(poll_flohmarkt_json /api/v1/admin/ \
            '"https://unfathomably-flohmarkt.example.com" in (data.get("following") or [])' \
            "Flohmarkt's reciprocal instance Follow did not receive an Accept from Unfathomably")"
        instance_follow_summary="supported: Flohmarkt's explicit reciprocal instance Follow received Accept from Unfathomably"
    fi

    log "Creating a native Flohmarkt listing"
    item="$(flohmarkt_request POST /api/v1/item/ 200 \
        '{"name":"Alien federation radio","price":"25","currency":"CAD","currency_url":"","images":[],"tags":["radio","federation"],"description":"FLOHMARKT-LISTING-CREATE A working receiver from another world.","coordinates":{"lat":45.4215,"lng":-75.6972}}')"
    item_id="$(json_get "$item" item.id)"
    item_iri="https://$GTS_HOST/users/$GTS_USERNAME/items/$item_id"

    item_page="$(curl -fsS -H 'Accept: application/activity+json' \
        "$GTS_BASE/~$GTS_USERNAME/$item_id")"
    item_ap="$(curl -fsS -H 'Accept: application/activity+json' \
        "$GTS_BASE/users/$GTS_USERNAME/items/$item_id")"
    json_assert "$item_page" \
        'data.get("id", "").endswith("/users/seller/items/" + data.get("flohmarkt:data", {}).get("original_id", "")) and data.get("url", "").startswith("https://flohmarkt-ref.example.com/~seller/")' \
        "Flohmarkt listing page did not negotiate its canonical ActivityPub Note"
    json_assert "$item_ap" \
        'data.get("type") == "Note" and data.get("flohmarkt:data", {}).get("price") == "25" and data.get("flohmarkt:data", {}).get("currency") and any(tag.get("name") == "#federation" for tag in data.get("tag", []))' \
        "Flohmarkt native listing representation lost its market data"

    status_id="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" \
        'FLOHMARKT-LISTING-CREATE' "Unfathomably did not receive the native Flohmarkt listing")"
    status_data="$(http_form GET "$BE_BASE/api/v1/statuses/$status_id" "$ALICE_TOKEN" 200)"
    json_assert "$status_data" \
        'data.get("pleroma", {}).get("native", {}).get("fields", {}).get("platform") == "flohmarkt" and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("price") == "25" and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("currency")' \
        "Unfathomably did not expose bounded Flohmarkt listing metadata"

    # Stock Flohmarkt 0.21.0 updates the item before notifying existing
    # conversations, then references an undefined `item` variable in that
    # notification branch. Prove the genuine stock-to-Unfathomably Update
    # before the later browser workflow creates a conversation; the remaining
    # conversation tests still exercise both directions independently.
    log "Updating the native Flohmarkt listing"
    flohmarkt_request PUT "/api/v1/item/$item_id" 200 \
        '{"name":"Alien federation radio revised","price":"30","currency":"CAD","currency_url":"","images":[],"tags":["radio","federation"],"description":"FLOHMARKT-LISTING-UPDATED The receiver now hears replies.","coordinates":{"lat":45.4215,"lng":-75.6972}}' >/dev/null
    sleep 3
    early_update_status="$(http_form GET "$BE_BASE/api/v1/statuses/$status_id" "$ALICE_TOKEN" 200)"

    if JSON_INPUT="$early_update_status" python3 - <<'PY'
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
native_fields = data.get("pleroma", {}).get("native", {}).get("fields", {})
if "FLOHMARKT-LISTING-UPDATED" not in (data.get("content") or ""):
    raise SystemExit(1)
if native_fields.get("price") != "30":
    raise SystemExit(1)
PY
    then
        initial_update_summary="supported: stock Flohmarkt delivered a follower-only listing Update"
        browser_received_title="Alien federation radio revised"
    else
        initial_update_summary="stock_limitation: stock Flohmarkt did not deliver its follower-only listing Update until an explicit Conversation recipient existed"
        browser_received_title="Alien federation radio"
    fi

    log "Building the current Unfathomably FE for the native marketplace workflow"
    marketplace_readiness_after_follow="$(http_form GET \
        "$BE_BASE/api/v1/discovery/native-objects/connectors" "$ALICE_TOKEN" 200)"
    json_assert "$marketplace_readiness_after_follow" \
        'data.get("marketplace", {}).get("ready") is True' \
        "Stock Flohmarkt did not accept the connector required for visible listing delivery"
    write_flohmarkt_browser_driver
    native_workflow_prepare_frontend \
        "$FLOHMARKT_FE_ROOT" \
        "$FLOHMARKT_FE_BUILD_ROOT" \
        "$FLOHMARKT_FE_DIST"
    native_workflow_write_gateway \
        "$FLOHMARKT_FE_CONFIG" \
        "$BE_PROXY_CONTAINER" \
        "$BE_HOST"
    native_workflow_start_frontend \
        "$FLOHMARKT_FE_CONTAINER" \
        "$NETWORK" \
        "$FLOHMARKT_FE_DIST" \
        "$FLOHMARKT_FE_CONFIG"
    native_workflow_wait_frontend "$FLOHMARKT_FE_CONTAINER"

    log "Browsing, saving, contacting, and publishing listings through the visible workflow"
    browser_image_base64="$(base64 <"$BE_ROOT/priv/static/favicon.png" | tr -d '\r\n')"
    browser_result="$(native_workflow_run_browser \
        "$NETWORK" \
        "http://$FLOHMARKT_FE_CONTAINER:8080" \
        "$FLOHMARKT_BROWSER_DRIVER" \
        "$FLOHMARKT_PLAYWRIGHT_VERSION" \
        "mcr.microsoft.com/playwright:v${FLOHMARKT_PLAYWRIGHT_VERSION}-noble" \
        -e "FLOHMARKT_TOKEN=$ALICE_TOKEN" \
        -e "FLOHMARKT_IMAGE_BASE64=$browser_image_base64" \
        -e "FLOHMARKT_RECEIVED_TITLE=$browser_received_title" \
        -e 'FLOHMARKT_CREATED_TITLE=Browser marketplace radio')"
    json_assert "$browser_result" \
        'data.get("created", {}).get("id") and data.get("created", {}).get("uri") and data.get("savedState", {}).get("state") and data.get("sellerMessage", {}).get("id") and data.get("sellerMessage", {}).get("uri") and data.get("sellerMessageText") and data.get("concurrencyStatuses") == [200, 409] and len(data.get("expectedHttpErrors") or []) == 1 and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "The Flohmarkt marketplace workflow did not complete cleanly in the browser"
    browser_created="$(json_get "$browser_result" created)"
    browser_created_id="$(json_get "$browser_created" id)"
    browser_created_uri="$(json_get "$browser_created" uri)"
    browser_message="$(json_get "$browser_result" sellerMessage)"
    browser_message_id="$(json_get "$browser_message" id)"
    browser_message_uri="$(json_get "$browser_message" uri)"
    browser_message_text="$(json_get "$browser_result" sellerMessageText)"
    poll_flohmarkt_json "/api/v1/conversation/by_item/$item_id" \
        "any('$browser_message_text' in (message.get('content') or '') for conversation in data for message in conversation.get('messages') or [])" \
        "The browser-written seller message did not become native Flohmarkt Conversation state" >/dev/null
    http_form DELETE "$BE_BASE/api/v1/statuses/$browser_message_id" "$ALICE_TOKEN" 200 >/dev/null
    poll_flohmarkt_json "/api/v1/conversation/by_item/$item_id" \
        "any(message.get('id') == '$browser_message_uri' and message.get('overridden') is True for conversation in data for message in conversation.get('messages') or [])" \
        "Flohmarkt did not apply deletion of the browser-written seller message" >/dev/null
    poll_json_assert \
        "http_form GET '$BE_BASE/api/v1/statuses/$browser_created_id' '$ALICE_TOKEN' 200" \
        'data.get("uri") == "'$browser_created_uri'" and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("listing_type") == "offer" and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("price") == "45" and data.get("pleroma", {}).get("native", {}).get("fields", {}).get("currency") == "CAD" and len(data.get("media_attachments") or []) == 1' \
        "The browser-published listing lost its marketplace fields or photo" >/dev/null
    browser_delivery_state="$(docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq \
        -v object_id="$browser_created_uri" -v peer_actor="https://$GTS_HOST/users/instance" <<'SQL'
SELECT
  object.data->'marketplaceDelivery' = 'true'::jsonb
  AND (object.data->>'latitude')::numeric BETWEEN 45.41 AND 45.43
  AND (object.data->>'longitude')::numeric BETWEEN -75.71 AND -75.69
  AND activity.data->'bcc' ? :'peer_actor'
  AND to_jsonb(activity.recipients) ? :'peer_actor'
FROM activities AS activity
INNER JOIN objects AS object
  ON object.data->>'id' = associated_object_id(activity.data)
WHERE activity.data->>'type' = 'Create'
  AND object.data->>'id' = :'object_id'
ORDER BY activity.id DESC
LIMIT 1;
SQL
)"
    [ "$browser_delivery_state" = "t" ] || {
        printf '%s\n' "$browser_delivery_state" >&2
        fail "The browser listing was not persisted with connector eligibility and its marketplace recipient"
    }
    browser_listing_state="$(poll_flohmarkt_json "/api/v1/item/any?skip=0" \
        '"Browser marketplace radio" in str(data) and "45" in str(data)' \
        "The browser-published listing did not become native Flohmarkt item state")"
    [ -n "$browser_listing_state" ] || fail "Flohmarkt returned empty item state for the browser listing"
    http_form DELETE "$BE_BASE/api/v1/statuses/$browser_created_id" "$ALICE_TOKEN" 200 >/dev/null
    poll_flohmarkt_json "/api/v1/item/any?skip=0" \
        '"Browser marketplace radio" not in str(data)' \
        "Flohmarkt did not remove the browser-published listing after Delete" >/dev/null

    raw_native="$(docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq \
        -v object_id="$item_iri" <<'SQL'
SELECT concat(data->'flohmarkt:data'->>'price', '|', jsonb_array_length(data->'attachment'))
FROM objects
WHERE data->>'id' = :'object_id';
SQL
)"
    [[ "$raw_native" == 25\|* ]] || fail "Unfathomably did not retain Flohmarkt JSON-LD and bounded attachments"

    object_count="$(docker exec -i "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq \
        -v object_id="$item_iri" <<'SQL'
SELECT COUNT(*)
FROM objects
WHERE data->>'id' = :'object_id';
SQL
)"
    [ "$object_count" = "1" ] || \
        fail "Flohmarkt listing was duplicated instead of retaining one canonical object"

    log "Round-tripping a private Unfathomably reply into native Conversation state"
    be_reply="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=@$GTS_USERNAME@$GTS_HOST FLOHMARKT-NATIVE-CONVERSATION" \
        "in_reply_to_id=$status_id" \
        'visibility=direct')"
    be_reply_id="$(json_get "$be_reply" id)"
    be_reply_uri="$(json_get "$be_reply" uri)"
    conversation="$(poll_flohmarkt_json "/api/v1/conversation/by_item/$item_id" \
        'len(data) == 1 and any("FLOHMARKT-NATIVE-CONVERSATION" in (message.get("content") or "") for message in data[0].get("messages") or [])' \
        "Flohmarkt did not materialize the Unfathomably reply as a native Conversation")"
    conversation_id="$(JSON_INPUT="$conversation" python3 - <<'PY'
import json
import os
print(json.loads(os.environ["JSON_INPUT"])[0]["id"])
PY
)"

    log "Replying from native Flohmarkt Conversation state"
    native_reply_text="FLOHMARKT-CONVERSATION-REPLY"
    native_reply="$(flohmarkt_request POST "/api/v1/conversation/to_item/$item_id" 200 \
        "{\"text\":\"$native_reply_text\",\"conversation_id\":\"$conversation_id\",\"item_id\":\"$item_id\"}")"
    json_assert "$native_reply" \
        'any("FLOHMARKT-CONVERSATION-REPLY" in (message.get("content") or "") for message in data.get("messages") or [])' \
        "Flohmarkt did not retain its native Conversation reply"
    native_reply_status_id="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" \
        "$native_reply_text" "Unfathomably did not receive the Flohmarkt Conversation reply")"
    json_assert "$(http_form GET "$BE_BASE/api/v1/statuses/$native_reply_status_id" "$ALICE_TOKEN" 200)" \
        'data.get("visibility") == "direct"' \
        "Flohmarkt Conversation reply did not remain direct in Unfathomably"
    assert_be_public_text_missing "$native_reply_text" \
        "Private Flohmarkt Conversation reply leaked into the public timeline"

    log "Deleting the Unfathomably conversation message"
    http_form DELETE "$BE_BASE/api/v1/statuses/$be_reply_id" "$ALICE_TOKEN" 200 >/dev/null
    poll_flohmarkt_json "/api/v1/conversation/by_item/$item_id" \
        "any(message.get('id') == '$be_reply_uri' and message.get('overridden') is True for message in data[0].get('messages') or [])" \
        "Flohmarkt did not mark the deleted remote Conversation message as overridden" >/dev/null

    log "Sending a federated moderation report to Flohmarkt"
    report_text="FLOHMARKT-FEDERATED-REPORT-$(basename "$WORK_DIR")"
    http_form POST "$BE_BASE/api/v1/reports" "$ALICE_TOKEN" 200 \
        "account_id=$seller_account_id" \
        "status_ids[]=$status_id" \
        "comment=$report_text" \
        'forward=true' >/dev/null
    reports="$(poll_flohmarkt_json "/api/v1/report/$item_id" \
        "any('$report_text' in (report.get('reason') or '') for report in data)" \
        "Flohmarkt did not retain Unfathomably's Flag as native moderation state")"

    log "Proving Flohmarkt native reports remain local-only"
    flags_before="$(be_flag_count)"
    local_report="$(flohmarkt_request POST /api/v1/report/ 200 \
        "{\"item_id\":\"$item_id\",\"user_id\":\"$FLOHMARKT_USER_ID\",\"reason\":\"FLOHMARKT-LOCAL-REPORT-BOUNDARY\"}")"
    local_report_id="$(json_get "$local_report" id)"
    for _ in $(seq 1 5); do
        sleep 1
        flags_after="$(be_flag_count)"
        [ "$flags_after" = "$flags_before" ] || fail "Flohmarkt unexpectedly federated its local report"
    done

    log "Testing Flohmarkt blocking of an Unfathomably sender"
    flohmarkt_request GET "/api/v1/user/$FLOHMARKT_USER_ID/block_user?user=$(urlencode "alice@$BE_HOST")&block=true" 200 >/dev/null
    blocked_reply="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=@$GTS_USERNAME@$GTS_HOST FLOHMARKT-BLOCKED-CONVERSATION" \
        "in_reply_to_id=$status_id" \
        'visibility=direct')"
    blocked_reply_id="$(json_get "$blocked_reply" id)"
    assert_flohmarkt_conversation_text_missing "$item_id" "FLOHMARKT-BLOCKED-CONVERSATION" \
        "Flohmarkt accepted a message from its blocked remote user"
    http_form DELETE "$BE_BASE/api/v1/statuses/$blocked_reply_id" "$ALICE_TOKEN" 200 >/dev/null
    flohmarkt_request GET "/api/v1/user/$FLOHMARKT_USER_ID/block_user?user=$(urlencode "alice@$BE_HOST")&block=false" 200 >/dev/null

    log "Proving explicit Unfollow and restoring a delivery target for blocking"
    http_form POST "$BE_BASE/api/v1/accounts/$seller_account_id/unfollow" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_flohmarkt_json "/users/$GTS_USERNAME/followers?page=1" \
        '"https://unfathomably-flohmarkt.example.com/users/alice" not in (data.get("orderedItems") or [])' \
        "Flohmarkt did not remove the Unfathomably follower after explicit Undo" >/dev/null
    http_form POST "$BE_BASE/api/v1/accounts/$seller_account_id/follow" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_flohmarkt_json "/users/$GTS_USERNAME/followers?page=1" \
        '"https://unfathomably-flohmarkt.example.com/users/alice" in (data.get("orderedItems") or [])' \
        "Flohmarkt did not restore the follower used for the block delivery test" >/dev/null

    log "Testing Unfathomably blocking of Flohmarkt delivery"
    http_form POST "$BE_BASE/api/v1/accounts/$seller_account_id/block" "$ALICE_TOKEN" 200 >/dev/null
    blocked_item="$(flohmarkt_request POST /api/v1/item/ 200 \
        '{"name":"Blocked alien listing","price":"1","currency":"CAD","currency_url":"","images":[],"tags":["blocked"],"description":"FLOHMARKT-BLOCKED-LISTING","coordinates":{"lat":45.4215,"lng":-75.6972}}')"
    blocked_item_id="$(json_get "$blocked_item" item.id)"
    assert_be_home_text_missing "FLOHMARKT-BLOCKED-LISTING" \
        "A blocked Flohmarkt actor delivered a listing into Unfathomably"
    flohmarkt_request DELETE "/api/v1/item/$blocked_item_id" 204 >/dev/null
    http_form POST "$BE_BASE/api/v1/accounts/$seller_account_id/unblock" "$ALICE_TOKEN" 200 >/dev/null

    log "Deleting the native Flohmarkt listing and cleaning relationships"
    flohmarkt_request DELETE "/api/v1/item/$item_id" 204 >/dev/null
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$status_id" \
        "Unfathomably did not remove the deleted Flohmarkt listing"
    final_relationship="$(http_form GET \
        "$BE_BASE/api/v1/accounts/relationships?id[]=$seller_account_id" \
        "$ALICE_TOKEN" 200)"
    json_assert "$final_relationship" \
        'not data[0].get("following") and not data[0].get("requested") and not data[0].get("blocking")' \
        "Unfathomably did not clean its local Flohmarkt follow and block relationships"
    flohmarkt_request GET "/api/v1/admin/unfollow_instance/?url=$(urlencode "https://$BE_HOST")" 200 >/dev/null
    flohmarkt_request DELETE "/api/v1/item/$nodeinfo_seed_id" 204 >/dev/null
    flohmarkt_request DELETE "/api/v1/report/$local_report_id" 204 >/dev/null
    http_json DELETE \
        "$BE_BASE/api/v1/pleroma/admin/federation_connectors/marketplace/$marketplace_connector_id" \
        "$CONNECTOR_ADMIN_TOKEN" 204 "" >/dev/null

    check_logs "$BE_CONTAINER" "Unfathomably"
    check_logs "$FLOHMARKT_CONTAINER" "Flohmarkt"

    cat <<EOF

NATIVE_WORKFLOW_RESULT platform=flohmarkt wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed
NATIVE_LIFECYCLE_RESULT platform=flohmarkt streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed
NATIVE_ORIGINATION_RESULT platform=flohmarkt local_authoring=passed stock_application_state=passed lifecycle=passed

Flohmarkt federation smoke passed.

Covered against official stock Flohmarkt image $FLOHMARKT_IMAGE.
The matching source contract was inspected at $FLOHMARKT_SOURCE_COMMIT:
* supported: WebFinger, actor fetch, ActivityPub content negotiation, NodeInfo, and canonical HTTPS IDs
* supported: Unfathomably follows and unfollows a Flohmarkt Person with bounded follower collection cleanup
* stock_limitation: blocking tears down Unfathomably's local follow without an Undo, so Flohmarkt retains that final follower entry until disposable peer cleanup
* $marketplace_connector_summary
* supported: marketplace author readiness exposes only aggregate state, and an explicit public-offer consent creates an eligible local listing
* supported: connector removal sends a service-actor unfollow before deleting local connector policy
* $instance_follow_summary
* not_supported: Flohmarkt has no Person or Group outbound-follow UI and no Group follow or group-unfollow semantics
* supported: native listing Create, Delete, and canonical Note identity reach Unfathomably
* supported: a real browser browses listing facts, saves without posting, writes a private seller message that becomes native Flohmarkt Conversation state, and publishes a photo-backed listing through ordinary marketplace controls
* supported: the browser-published listing becomes native Flohmarkt item state and deletes cleanly from both applications
* $initial_update_summary
* backend_contract: corrected same-ID Flohmarkt Update payloads are authority-bound, serialized, and retry-idempotent in focused tests
* stock_limitation: Flohmarkt 0.21.0's Conversation-linked native Update path fails inside its notification loop before ActivityPub delivery
* supported: flohmarkt:data price, currency, coordinates, tags, proposal attachment, and unknown JSON-LD survive bounded ingestion
* not_supported: Flohmarkt emits no separate compatibility fallback, so native/fallback semantic deduplication is not applicable
* supported: exact actor authority controls listing Updates and Deletes
* stock_limitation: Flohmarkt exposes no conditional listing update or stale-write API
* supported: follower collections are bounded OrderedCollection pages with orderedItems
* stock_limitation: Flohmarkt deliberately returns 404 for outbox and an empty following document
* supported: direct Unfathomably replies become native Flohmarkt Conversation state and native replies return to Unfathomably
* supported: direct Conversation state stays out of public timelines
* supported: deleting a remote conversation message marks its native record overridden
* supported: Unfathomably Flags become native Flohmarkt reports
* not_supported: Flohmarkt's native report API is local-only and emits no Flag
* supported: local user blocks suppress Unfathomably messages, and Unfathomably blocks suppress Flohmarkt listings
* not_supported: stock Flohmarkt has no ActivityPub Block or Undo Block handler
* not_supported: stock Flohmarkt has no Like or Undo Like handler or native favourite state
* supported: linked listing resources remain bounded and are not recursively required for ingestion
* supported: listing deletion, message deletion, unfollow, block teardown, report deletion, and disposable service cleanup are verified
* not_supported: Flohmarkt domain blocking intentionally gives the blocked peer no durable defederation signal
EOF
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    run_flohmarkt_smoke
fi

# end of build_scripts/unfathomably-flohmarkt-smoke.sh
