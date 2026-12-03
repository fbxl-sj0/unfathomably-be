#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-bookwyrm-smoke.sh
#
# Purpose:
#
#   Run an unmodified BookWyrm instance against Unfathomably and verify both
#   ActivityPub delivery and the resulting native application state.
#
# Responsibilities:
#
#   * pull or reuse the pinned upstream BookWyrm image, with a source-build fallback
#   * exercise account relationships, statuses, native book statuses, and Likes
#   * prove native Review and compatibility Article semantic deduplication
#   * exercise replies, Updates, Deletes, Blocks, and federated reports
#   * prove shelves, progress, review publication, and removal in a real browser
#   * keep unsupported Group and defederation behavior explicit
#
# This file intentionally does NOT contain:
#
#   * patched BookWyrm source or images
#   * production credentials
#   * synthetic activities substituted for BookWyrm model behavior
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"
NATIVE_BROWSER_HELPER="$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"

if [ ! -f "$FAMILY_HARNESS" ] || [ ! -f "$NATIVE_BROWSER_HELPER" ]; then
    printf 'Required federation harness or native browser helper is missing\n' >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-bookwyrm-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-bookwyrm.test}"
export BE_PORT="${BE_PORT:-5131}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_bookwyrm_smoke_be}"
export GTS_HOST="${GTS_HOST:-bookwyrm-ref.test}"
export GTS_PORT="${GTS_PORT:-5132}"
export GTS_APP_PORT=8000
export GTS_LABEL=BookWyrm
export GTS_USERNAME=reader
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443

# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

# shellcheck source=unfathomably-native-workflow-browser.sh
source "$NATIVE_BROWSER_HELPER"

BOOKWYRM_REFERENCE_ROOT="${UNFATHOMABLY_SMOKE_REFERENCE_DIR:-${HOME:-/tmp}/unfathomably-smoke/reference}"
BOOKWYRM_SOURCE="${BOOKWYRM_SOURCE:-$BOOKWYRM_REFERENCE_ROOT/bookwyrm}"
BOOKWYRM_IMAGE="${BOOKWYRM_IMAGE:-ghcr.io/bookwyrm-social/bookwyrm:v0.9.3}"
BOOKWYRM_DB_CONTAINER="${SMOKE_PREFIX}-bookwyrm-db"
BOOKWYRM_REDIS_ACTIVITY_CONTAINER="${SMOKE_PREFIX}-bookwyrm-redis-activity"
BOOKWYRM_REDIS_BROKER_CONTAINER="${SMOKE_PREFIX}-bookwyrm-redis-broker"
BOOKWYRM_WORKER_CONTAINER="${SMOKE_PREFIX}-bookwyrm-worker"
BOOKWYRM_DB_IMAGE="${BOOKWYRM_DB_IMAGE:-postgres:17-alpine}"
BOOKWYRM_REDIS_IMAGE="${BOOKWYRM_REDIS_IMAGE:-redis:7-alpine}"
BOOKWYRM_DB_NAME="${BOOKWYRM_DB_NAME:-bookwyrm}"
BOOKWYRM_DB_USER="${BOOKWYRM_DB_USER:-bookwyrm}"
BOOKWYRM_DB_PASSWORD="${BOOKWYRM_DB_PASSWORD:-bookwyrm-smoke-database-password}"
BOOKWYRM_REDIS_ACTIVITY_PASSWORD="${BOOKWYRM_REDIS_ACTIVITY_PASSWORD:-bookwyrm-smoke-activity-password}"
BOOKWYRM_REDIS_BROKER_PASSWORD="${BOOKWYRM_REDIS_BROKER_PASSWORD:-bookwyrm-smoke-broker-password}"
BOOKWYRM_PASSWORD="${BOOKWYRM_PASSWORD:-bookwyrm-smoke-password-12345}"
BOOKWYRM_ACTOR="https://$GTS_HOST/user/$GTS_USERNAME"
BOOKWYRM_FE_ROOT="${BOOKWYRM_FE_ROOT:-$SCRIPT_DIR/../../unfathomably-fe}"
BOOKWYRM_FE_CONTAINER="${SMOKE_PREFIX}-fe"
BOOKWYRM_FE_BUILD_ROOT="$WORK_DIR/unfathomably-fe-build"
BOOKWYRM_FE_DIST="$WORK_DIR/unfathomably-fe-dist"
BOOKWYRM_FE_CONFIG="$WORK_DIR/unfathomably-fe-nginx.conf"
BOOKWYRM_BROWSER_DRIVER="$WORK_DIR/bookwyrm-browser.cjs"
BOOKWYRM_PLAYWRIGHT_VERSION="${BOOKWYRM_PLAYWRIGHT_VERSION:-1.62.1}"

BOOKWYRM_ENV=(
    -e "DOMAIN=$GTS_HOST"
    -e 'ALLOWED_HOSTS=*'
    -e 'DEBUG=false'
    -e 'SECRET_KEY=bookwyrm-smoke-secret-key-0123456789abcdefghijklmnopqrstuvwxyz'
    -e 'LANGUAGE_CODE=en-us'
    -e 'DEFAULT_LANGUAGE=English'
    -e 'STATIC_ROOT=/app/static'
    -e 'MEDIA_ROOT=/app/images'
    -e 'ENABLE_PREVIEW_IMAGES=false'
    -e 'ENABLE_THUMBNAIL_GENERATION=false'
    -e 'EMAIL_BACKEND=django.core.mail.backends.console.EmailBackend'
    -e 'EMAIL_HOST=localhost'
    -e 'EMAIL_PORT=25'
    -e 'EMAIL_HOST_USER=bookwyrm-smoke'
    -e 'EMAIL_HOST_PASSWORD=bookwyrm-smoke'
    -e 'EMAIL_USE_TLS=false'
    -e 'EMAIL_USE_SSL=false'
    -e "POSTGRES_HOST=$BOOKWYRM_DB_CONTAINER"
    -e 'PGPORT=5432'
    -e "POSTGRES_DB=$BOOKWYRM_DB_NAME"
    -e "POSTGRES_USER=$BOOKWYRM_DB_USER"
    -e "POSTGRES_PASSWORD=$BOOKWYRM_DB_PASSWORD"
    -e "REDIS_ACTIVITY_HOST=$BOOKWYRM_REDIS_ACTIVITY_CONTAINER"
    -e 'REDIS_ACTIVITY_PORT=6379'
    -e "REDIS_ACTIVITY_PASSWORD=$BOOKWYRM_REDIS_ACTIVITY_PASSWORD"
    -e "REDIS_BROKER_HOST=$BOOKWYRM_REDIS_BROKER_CONTAINER"
    -e 'REDIS_BROKER_PORT=6379'
    -e "REDIS_BROKER_PASSWORD=$BOOKWYRM_REDIS_BROKER_PASSWORD"
    -e 'SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt'
    -e 'REQUESTS_CA_BUNDLE=/etc/ssl/certs/ca-certificates.crt'
)

log_bookwyrm_container_if_present() {
    local container="$1"

    if docker container inspect "$container" >/dev/null 2>&1; then
        docker logs "$container" >&2 || true
    fi
}

cleanup_bookwyrm_smoke() {
    local status="$?"

    if [ "$status" -ne 0 ]; then
        log_bookwyrm_container_if_present "$GTS_CONTAINER"
        log_bookwyrm_container_if_present "${SMOKE_PREFIX}-gts-proxy"
        log_bookwyrm_container_if_present "${SMOKE_PREFIX}-be"
        log_bookwyrm_container_if_present "${SMOKE_PREFIX}-be-proxy"
        log_bookwyrm_container_if_present "$BOOKWYRM_WORKER_CONTAINER"
    fi

    if [ "$KEEP_CONTAINERS" = "1" ]; then
        cleanup "$status"
    fi

    docker rm -f -v \
        "$BOOKWYRM_FE_CONTAINER" \
        "$BOOKWYRM_WORKER_CONTAINER" \
        "$BOOKWYRM_REDIS_BROKER_CONTAINER" \
        "$BOOKWYRM_REDIS_ACTIVITY_CONTAINER" \
        "$BOOKWYRM_DB_CONTAINER" >/dev/null 2>&1 || true
    cleanup "$status"
}

trap cleanup_bookwyrm_smoke EXIT

ensure_bookwyrm_image() {
    local compatible_dockerfile="$WORK_DIR/BookWyrm.Dockerfile"

    if docker image inspect "$BOOKWYRM_IMAGE" >/dev/null 2>&1; then
        return 0
    fi

    case "$BOOKWYRM_IMAGE" in
        ghcr.io/bookwyrm-social/bookwyrm:*|ghcr.io/bookwyrm-social/bookwyrm@sha256:*)
            log "Pulling pinned upstream BookWyrm image $BOOKWYRM_IMAGE"
            docker pull "$BOOKWYRM_IMAGE"
            return 0
            ;;
    esac

    [ -f "$BOOKWYRM_SOURCE/Dockerfile" ] || \
        fail "BookWyrm source checkout not found at $BOOKWYRM_SOURCE"

    log "Building stock BookWyrm image from $BOOKWYRM_SOURCE"

    if docker buildx version >/dev/null 2>&1; then
        DOCKER_BUILDKIT=1 docker build -t "$BOOKWYRM_IMAGE" "$BOOKWYRM_SOURCE"
        return 0
    fi

    #
    # Some dedicated smoke hosts have Docker's classic builder but not the
    # optional buildx client. Cache mounts only affect build speed, so remove
    # those hints from a disposable Dockerfile instead of modifying upstream
    # BookWyrm or maintaining a forked image definition.
    #
    sed -E \
        's/^RUN (--mount=[^ ]+ )+/RUN /' \
        "$BOOKWYRM_SOURCE/Dockerfile" >"$compatible_dockerfile"
    DOCKER_BUILDKIT=0 docker build \
        -f "$compatible_dockerfile" \
        -t "$BOOKWYRM_IMAGE" \
        "$BOOKWYRM_SOURCE"
}

wait_bookwyrm_postgres() {
    local stable=0

    for _ in $(seq 1 120); do
        if docker exec "$BOOKWYRM_DB_CONTAINER" \
            pg_isready -U "$BOOKWYRM_DB_USER" -d "$BOOKWYRM_DB_NAME" >/dev/null 2>&1; then
            stable=$((stable + 1))

            if [ "$stable" -ge 3 ]; then
                return 0
            fi
        else
            stable=0
        fi

        sleep 1
    done

    fail "BookWyrm PostgreSQL did not become ready"
}

start_bookwyrm_dependencies() {
    docker run -d \
        --name "$BOOKWYRM_DB_CONTAINER" \
        --hostname "$BOOKWYRM_DB_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$BOOKWYRM_DB_CONTAINER" \
        -e "POSTGRES_DB=$BOOKWYRM_DB_NAME" \
        -e "POSTGRES_USER=$BOOKWYRM_DB_USER" \
        -e "POSTGRES_PASSWORD=$BOOKWYRM_DB_PASSWORD" \
        "$BOOKWYRM_DB_IMAGE" >/dev/null

    docker run -d \
        --name "$BOOKWYRM_REDIS_ACTIVITY_CONTAINER" \
        --hostname "$BOOKWYRM_REDIS_ACTIVITY_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$BOOKWYRM_REDIS_ACTIVITY_CONTAINER" \
        "$BOOKWYRM_REDIS_IMAGE" \
        redis-server --requirepass "$BOOKWYRM_REDIS_ACTIVITY_PASSWORD" >/dev/null

    docker run -d \
        --name "$BOOKWYRM_REDIS_BROKER_CONTAINER" \
        --hostname "$BOOKWYRM_REDIS_BROKER_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$BOOKWYRM_REDIS_BROKER_CONTAINER" \
        "$BOOKWYRM_REDIS_IMAGE" \
        redis-server --requirepass "$BOOKWYRM_REDIS_BROKER_PASSWORD" >/dev/null
}

start_bookwyrm() {
    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        --entrypoint /bin/bash \
        "${BOOKWYRM_ENV[@]}" \
        -v "$SMOKE_CA_CERT:/usr/local/share/ca-certificates/unfathomably-smoke.crt:ro" \
        "$BOOKWYRM_IMAGE" \
        -lc 'set -euo pipefail; export PATH=/venv/bin:$PATH; update-ca-certificates >/dev/null; exec /entrypoint.sh gunicorn bookwyrm.wsgi:application' >/dev/null

    start_gts_proxy
}

wait_bookwyrm() {
    for _ in $(seq 1 240); do
        if curl -fsS "$GTS_BASE/" >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    fail "Timed out waiting for BookWyrm at $GTS_BASE"
}

start_bookwyrm_worker() {
    docker run -d \
        --name "$BOOKWYRM_WORKER_CONTAINER" \
        --hostname "$BOOKWYRM_WORKER_CONTAINER" \
        --network "$NETWORK" \
        --entrypoint /bin/bash \
        "${BOOKWYRM_ENV[@]}" \
        -v "$SMOKE_CA_CERT:/usr/local/share/ca-certificates/unfathomably-smoke.crt:ro" \
        "$BOOKWYRM_IMAGE" \
        -lc 'set -euo pipefail; export PATH=/venv/bin:$PATH; update-ca-certificates >/dev/null; exec celery -A celerywyrm worker --pool=threads --concurrency=4 -l info -Q high_priority,medium_priority,low_priority,streams,images,suggested_users,email,connectors,lists,inbox,imports,import_triggered,broadcast,misc' >/dev/null
}

bookwyrm_shell() {
    docker exec "$GTS_CONTAINER" python manage.py shell -c "$1"
}

bookwyrm_value() {
    bookwyrm_shell "$1" 2>/dev/null | tail -n 1
}

poll_bookwyrm_value() {
    local code="$1"
    local expected="$2"
    local message="$3"
    local diagnostic="${4:-}"
    local result=""

    for _ in $(seq 1 18); do
        result="$(bookwyrm_value "$code" || true)"

        if [ "$result" = "$expected" ]; then
            return 0
        fi

        sleep 10
    done

    printf '%s\n' "$result" >&2
    if [ -n "$diagnostic" ]; then
        result="$(bookwyrm_value "$diagnostic" || true)"
        log "BookWyrm relationship state at timeout: $result"
    fi
    fail "$message"
}

create_bookwyrm_user() {
    bookwyrm_shell "from bookwyrm import models; site=models.SiteSettings.get(); site.install_mode=False; site.allow_registration=False; site.disable_federation=False; site.save(); user=models.User.objects.filter(localname='$GTS_USERNAME', local=True).first() or models.User.objects.create_user('$GTS_USERNAME@$GTS_HOST', '$GTS_USERNAME@$GTS_HOST', '$BOOKWYRM_PASSWORD', local=True, localname='$GTS_USERNAME', name='BookWyrm smoke reader', bookwyrm_user=True); user.manually_approves_followers=False; user.is_discoverable=True; user.save(broadcast=False); print(user.remote_id)" >/dev/null
}

resolve_alice_in_bookwyrm() {
    local alice_ap_id="$1"

    bookwyrm_value "from bookwyrm import activitypub, models; user=activitypub.resolve_remote_id('$alice_ap_id', model=models.User); print(user.remote_id)"
}

poll_be_report_by_text() {
    local text="$1"
    local message="$2"
    local result=""

    for _ in $(seq 1 90); do
        result="$(docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atc \
            "SELECT data->>'content' FROM activities WHERE data->>'type' = 'Flag' ORDER BY inserted_at DESC LIMIT 20;" || true)"

        if [[ "$result" == *"$text"* ]]; then
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

assert_public_timeline_missing() {
    local text="$1"
    local result

    result="$(http_form GET "$BE_BASE/api/v1/timelines/public?limit=40" "" 200)"

    if JSON_INPUT="$result" EXPECTED_TEXT="$text" python3 - <<'PY'
import json
import os

text = os.environ["EXPECTED_TEXT"]
for status in json.loads(os.environ["JSON_INPUT"]):
    if text in (status.get("content") or ""):
        raise SystemExit(1)
PY
    then
        return 0
    fi

    fail "Follower-only BookWyrm status leaked into Unfathomably's public timeline"
}

write_bookwyrm_browser_driver() {
    cat >"$BOOKWYRM_BROWSER_DRIVER" <<'EOF'
/*
 * BookWyrm human-workflow browser driver
 * ---------------------------------------
 *
 * This disposable driver uses the visible Unfathomably reader workflow. The
 * parent harness separately verifies authoritative BookWyrm application state.
 */

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.BOOKWYRM_TOKEN;
const bookUri = process.env.BOOKWYRM_BOOK_URI;
const bookTitle = process.env.BOOKWYRM_BOOK_TITLE;
const reviewText = process.env.BOOKWYRM_REVIEW_TEXT;

const asJson = async (response) => {
  const text = await response.text();
  try {
    return JSON.parse(text);
  } catch (_error) {
    throw new Error(`Expected JSON from ${response.url()}, received ${text.slice(0, 200)}`);
  }
};

const requestPath = (response) => new URL(response.url()).pathname;

const main = async () => {
  if (!site || !token || !bookUri || !bookTitle || !reviewText) {
    throw new Error('BookWyrm browser workflow environment is incomplete');
  }

  const verifyResponse = await fetch(`${site}/api/v1/accounts/verify_credentials`, {
    headers: { authorization: `Bearer ${token}` },
  });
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

  const browser = await chromium.launch({ headless: true });
  // The disposable smoke network uses its own short-lived CA. Production
  // browsers must never bypass certificate validation; this isolated context
  // explicitly trusts only the test topology exercised by the harness.
  const context = await browser.newContext({ ignoreHTTPSErrors: true });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, 'bookwyrm');
  const browserErrors = [];
  const httpErrors = [];
  const serverErrors = [];
  const expectedHttpErrors = [];
  const webSockets = [];

  page.on('console', (message) => {
    const text = message.text();

    if (message.type() === 'error' && !text.includes('status of 409 (Conflict)')) {
      browserErrors.push(text);
    }
  });
  page.on('pageerror', (error) => browserErrors.push(String(error)));
  page.on('response', (response) => {
    if (response.status() === 409 && requestPath(response) === '/api/v1/book_shelves') {
      expectedHttpErrors.push(`${response.status()} ${response.url()}`);
    } else if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
    if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
  });
  page.on('websocket', (socket) => {
    webSockets.push(socket.url());
    socket.on('socketerror', (error) => browserErrors.push(`WebSocket ${socket.url()}: ${error}`));
  });

  try {
    const statusCountBefore = Number(account.statuses_count || 0);
    const waitForShelf = async (predicate, description) => {
      for (let attempt = 0; attempt < 60; attempt += 1) {
        const shelves = await asJson(await fetch(`${site}/api/v1/book_shelves`, {
          headers: { authorization: `Bearer ${token}` },
        }));
        const entry = (shelves.shelves || [])
          .flatMap(shelf => shelf.items || [])
          .find(item => item.book_uri === bookUri);
        if (predicate(entry, shelves)) return { entry, shelves };
        await page.waitForTimeout(250);
      }
      throw new Error(`Shelf state did not converge after ${description}`);
    };
    const resolvedPath = `/worlds/books?view=search&resolve=${encodeURIComponent(bookUri)}`;
    await page.goto(`${site}${resolvedPath}`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.getByText(bookTitle, { exact: true }).first().waitFor({ timeout: 90000 });
    audit.pass('discover-catalog-book');

    const wantToRead = page.getByRole('button', { name: 'Want to read' }).first();
    await audit.requireVisibleControl('Want to read', wantToRead);
    await audit.requireNaturalInstrument('reading shelf', wantToRead);
    await wantToRead.click();
    await page.getByRole('button', { name: 'Start reading' }).first().waitFor({ timeout: 30000 });
    await waitForShelf(entry => entry?.shelf === 'to-read', 'choosing Want to read');

    let credentials = await asJson(await fetch(`${site}/api/v1/accounts/verify_credentials`, {
      headers: { authorization: `Bearer ${token}` },
    }));
    if (Number(credentials.statuses_count || 0) !== statusCountBefore) {
      throw new Error('Adding a shelf entry unexpectedly published a status');
    }
    await audit.directPass('add-to-shelf-without-posting');

    await page.goto(`${site}/worlds/books?view=library`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.getByText(bookTitle, { exact: true }).first().waitFor({ timeout: 60000 });

    const startReading = page.getByRole('button', { name: 'Start reading' }).first();
    await audit.requireVisibleControl('Start reading', startReading);
    await startReading.click();
    await page.getByRole('button', { name: 'Finish reading' }).first().waitFor({ timeout: 30000 });
    await waitForShelf(entry => entry?.shelf === 'reading', 'starting the book');

    const progress = page.getByLabel('Reading progress').first();
    const saveProgress = page.getByRole('button', { name: 'Save progress' }).first();
    await audit.requireVisibleControl('Reading progress', progress);
    const readingProgress = progress.locator(
      'xpath=ancestor::*[.//button[normalize-space()="Save progress"]][1]',
    );
    await audit.requireNaturalInstrument('reading progress', readingProgress);
    await progress.focus();
    await progress.press('Home');
    for (let percent = 0; percent < 25; percent += 1) await progress.press('ArrowRight');
    await audit.requireVisibleControl('Save progress', saveProgress);
    await saveProgress.click();
    await waitForShelf(
      entry => entry?.shelf === 'reading' && entry.progress === 25 && entry.progress_mode === 'percent',
      'saving 25 percent progress',
    );

    const shelves = await asJson(await fetch(`${site}/api/v1/book_shelves`, {
      headers: { authorization: `Bearer ${token}` },
    }));
    const readingEntry = (shelves.shelves || [])
      .flatMap(shelf => shelf.items || [])
      .find(entry => entry.book_uri === bookUri);
    if (!readingEntry || readingEntry.shelf !== 'reading' || readingEntry.progress !== 25 || readingEntry.progress_mode !== 'percent') {
      throw new Error('Visible reading progress did not reach the private shelf API');
    }

    credentials = await asJson(await fetch(`${site}/api/v1/accounts/verify_credentials`, {
      headers: { authorization: `Bearer ${token}` },
    }));
    if (Number(credentials.statuses_count || 0) !== statusCountBefore) {
      throw new Error('Reading progress unexpectedly published a status');
    }
    await audit.directPass('track-progress-without-posting');

    const concurrentPage = await context.newPage();
    concurrentPage.on('console', (message) => {
      const text = message.text();

      // Chromium duplicates the deliberately provoked optimistic-lock conflict
      // as a pathless console error. The response listener below still proves
      // that exactly one expected conflict came from the shelf endpoint.
      if (message.type() === 'error' && !text.includes('status of 409 (Conflict)')) {
        browserErrors.push(text);
      }
    });
    concurrentPage.on('pageerror', (error) => browserErrors.push(String(error)));
    concurrentPage.on('response', (response) => {
      if (response.status() === 409 && requestPath(response) === '/api/v1/book_shelves') {
        expectedHttpErrors.push(`${response.status()} ${response.url()}`);
      } else if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
      if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
    });
    concurrentPage.on('websocket', (socket) => {
      webSockets.push(socket.url());
      socket.on('socketerror', (error) => browserErrors.push(`WebSocket ${socket.url()}: ${error}`));
    });

    await concurrentPage.goto(`${site}/worlds/books?view=library`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await concurrentPage.getByText(bookTitle, { exact: true }).first().waitFor({ timeout: 60000 });

    const concurrentProgressToggle = concurrentPage.getByRole('button', { name: 'Update progress' }).first();
    await audit.requireVisibleControl('Update progress in the second tab', concurrentProgressToggle);
    await concurrentProgressToggle.click();

    const concurrentProgress = concurrentPage.getByLabel('Reading progress').first();
    const concurrentSave = concurrentPage.getByRole('button', { name: 'Save progress' }).first();
    await audit.requireVisibleControl('Reading progress in the second tab', concurrentProgress);
    await progress.fill('60');
    await concurrentProgress.fill('65');

    const primaryResponsePromise = page.waitForResponse(
      response => requestPath(response) === '/api/v1/book_shelves' && response.request().method() === 'POST',
      { timeout: 30000 },
    );
    const concurrentResponsePromise = concurrentPage.waitForResponse(
      response => requestPath(response) === '/api/v1/book_shelves' && response.request().method() === 'POST',
      { timeout: 30000 },
    );
    audit.allowConsoleErrorOnce('Failed to load resource: the server responded with a status of 409 (Conflict)');
    await Promise.all([saveProgress.click(), concurrentSave.click()]);
    const concurrentResponses = await Promise.all([primaryResponsePromise, concurrentResponsePromise]);
    const concurrencyStatuses = concurrentResponses.map(response => response.status()).sort();
    if (concurrencyStatuses.join(',') !== '200,409') {
      throw new Error(`Concurrent reading updates returned ${concurrencyStatuses.join(',')} instead of one success and one conflict`);
    }

    const failedPage = concurrentResponses[0].status() === 409 ? page : concurrentPage;
    await failedPage.getByRole('alert').getByText('Your reading state changed elsewhere.', { exact: false }).waitFor({ timeout: 30000 });
    const retryProgress = failedPage.getByLabel('Reading progress').first();
    await retryProgress.fill('70');
    const retryResponsePromise = failedPage.waitForResponse(
      response => requestPath(response) === '/api/v1/book_shelves' && response.request().method() === 'POST',
      { timeout: 30000 },
    );
    await failedPage.getByRole('button', { name: 'Save progress' }).first().click();
    const retryResponse = await retryResponsePromise;
    if (retryResponse.status() !== 200) throw new Error(`Reading-state retry returned ${retryResponse.status()}`);
    await waitForShelf(
      entry => entry?.shelf === 'reading' && entry.progress === 70 && entry.progress_mode === 'percent',
      'retrying after a simultaneous-tab conflict',
    );

    const reviewLink = page.getByRole('link', { name: 'Review' }).first();
    await audit.requireVisibleControl('Review book', reviewLink);
    await reviewLink.click();
    const publishReview = page.getByRole('button', { name: 'Publish review' });
    await publishReview.waitFor({ timeout: 60000 });
    const rating = page.getByRole('button', { name: '4 out of 5 stars' });
    const review = page.getByLabel('Your review');
    const reviewEditor = review.locator('xpath=ancestor::form[1]');
    await audit.requireNaturalInstrument('review editor', reviewEditor);
    await audit.requireVisibleControl('Book rating', rating);
    await rating.click();
    await audit.requireVisibleControl('Book review', review);
    await review.fill(reviewText);
    const responsePromise = page.waitForResponse(
      response => requestPath(response) === '/api/v1/discovery/native-objects'
        && response.request().method() === 'POST',
      { timeout: 30000 },
    );
    await audit.requireVisibleControl('Publish review', publishReview);
    const reviewStreamCheckpoint = audit.streamCheckpoint();
    await publishReview.click();
    const created = await asJson(await responsePromise);

    credentials = await asJson(await fetch(`${site}/api/v1/accounts/verify_credentials`, {
      headers: { authorization: `Bearer ${token}` },
    }));
    if (Number(credentials.statuses_count || 0) !== statusCountBefore + 1) {
      throw new Error('The visible review workflow did not publish exactly one status');
    }
    await audit.requireStreamUpdate(reviewStreamCheckpoint, 'published book review');
    await audit.directPass('publish-deliberate-review');

    await page.goto(`${site}/worlds/books?view=library`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.getByText(bookTitle, { exact: true }).first().waitFor({ timeout: 60000 });
    const removeBook = page.getByRole('button', { name: 'Remove from my books' }).first();
    await audit.requireVisibleControl('Remove from my books', removeBook);
    await removeBook.click();
    await waitForShelf(entry => !entry, 'removing the book');
    await page.getByText('Your shelves are ready', { exact: true }).waitFor({ timeout: 30000 });

    const emptyShelves = await asJson(await fetch(`${site}/api/v1/book_shelves`, {
      headers: { authorization: `Bearer ${token}` },
    }));
    if (emptyShelves.total !== 0) throw new Error('Removing the book did not empty the disposable library');

    audit.pass('remove-from-library');
    audit.finish([
      'discover-catalog-book',
      'add-to-shelf-without-posting',
      'track-progress-without-posting',
      'publish-deliberate-review',
      'remove-from-library',
    ]);
    await page.waitForTimeout(1000);
    process.stdout.write(JSON.stringify({
      browserErrors,
      created,
      concurrencyStatuses,
      expectedHttpErrors,
      httpErrors,
      reviewText,
      serverErrors,
      statusCountBefore,
      webSockets,
    }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    console.error(JSON.stringify({
      bookWyrmBrowserFailure: {
        bodyText: bodyText.slice(0, 4000),
        browserErrors,
        error: String(error),
        expectedHttpErrors,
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

/* end of bookwyrm-browser.cjs */
EOF
}

# Resolve through stock BookWyrm's real HTTP/serializer/model path. These are
# pull and explicit-refresh checks, not claims of unsolicited inbox delivery.
bookwyrm_catalogue_stock_record() {
    local model="$1" uri="$2" refresh="${3:-0}"
    case "$model" in Author|Work|Edition) ;; *) fail "Invalid catalogue model" ;; esac
    [[ "$refresh" == 0 || "$refresh" == 1 ]] || fail "Invalid catalogue refresh mode"
    docker exec \
        -e "CATALOGUE_MODEL=$model" -e "CATALOGUE_URI=$uri" \
        -e "CATALOGUE_REFRESH=$refresh" "$GTS_CONTAINER" \
        python manage.py shell -c "import os,json; from bookwyrm import activitypub,models; model=getattr(models,os.environ['CATALOGUE_MODEL']); record=activitypub.resolve_remote_id(os.environ['CATALOGUE_URI'],model=model,refresh=os.environ['CATALOGUE_REFRESH']=='1'); assert record is not None; print(json.dumps({'id':record.origin_id or record.remote_id,'title':getattr(record,'title',getattr(record,'name','')),'authors':[author.origin_id or author.remote_id for author in record.authors.all()] if hasattr(record,'authors') else [],'work':(record.parent_work.origin_id or record.parent_work.remote_id) if hasattr(record,'parent_work') and record.parent_work else None,'isbn13':getattr(record,'isbn_13',None),'cover':bool(getattr(record,'cover',None))}))" | tail -n 1
}

bookwyrm_catalogue_payload() {
    python3 - "$@" <<'PY'
import json
import sys

action, title, authors, work, media = sys.argv[1:]
fields = {"book_action": action}
if action != "author":
    fields["author_uris"] = json.loads(authors)
if work:
    fields.update(isbn="9780140328721", pages="240", publisher="Smoke publisher")
payload = {"template": "book_" + action, "title": title,
           "content": "Isolated catalogue interoperability fixture.",
           "visibility": "public", "fields": fields}
if work:
    payload["reference_url"] = work
if media:
    payload["media_ids"] = [media]
print(json.dumps(payload))
PY
}

run_bookwyrm_catalogue_origination() {
    local before after first second work edition cover stock payload cover_response cover_status cover_body
    local first_uri second_uri work_uri edition_uri authors work_activity cover_id
    before="$(http_form GET "$BE_BASE/api/v1/accounts/verify_credentials" "$ALICE_TOKEN" 200)"
    payload="$(bookwyrm_catalogue_payload author 'Catalogue author one' '[]' '' '')"
    first="$(http_json POST "$BE_BASE/api/v1/discovery/native-objects" "$ALICE_TOKEN" 200 "$payload")"
    payload="$(bookwyrm_catalogue_payload author 'Catalogue author two' '[]' '' '')"
    second="$(http_json POST "$BE_BASE/api/v1/discovery/native-objects" "$ALICE_TOKEN" 200 "$payload")"
    first_uri="$(json_get "$first" catalogue_record.id)"
    second_uri="$(json_get "$second" catalogue_record.id)"
    authors="$(python3 - "$first_uri" "$second_uri" <<'PY'
import json, sys
print(json.dumps(sys.argv[1:]))
PY
    )"
    stock="$(bookwyrm_catalogue_stock_record Author "$first_uri")"
    json_assert "$stock" 'data.get("title") == "Catalogue author one"' "Stock BookWyrm did not resolve the first local author"
    stock="$(bookwyrm_catalogue_stock_record Author "$second_uri")"
    json_assert "$stock" 'data.get("title") == "Catalogue author two"' "Stock BookWyrm did not resolve the second local author"

    payload="$(bookwyrm_catalogue_payload work 'Locally authored catalogue work' "$authors" '' '')"
    work="$(http_json POST "$BE_BASE/api/v1/discovery/native-objects" "$ALICE_TOKEN" 200 "$payload")"
    work_uri="$(json_get "$work" catalogue_record.id)"
    work_activity="$(json_get "$work" catalogue_record.activity_id)"
    stock="$(bookwyrm_catalogue_stock_record Work "$work_uri")"
    # BookWyrm rehomes catalogue IDs; its origin_id preserves the source identity.
    json_assert "$stock" "data.get('title') == 'Locally authored catalogue work' and len(data.get('authors') or []) == 2 and set(data.get('authors') or []) == set($authors)" "Stock BookWyrm did not retain the authored work and both authors"

    # A tiny owned image exercises real cover downloading without allocating
    # a large media fixture or borrowing production uploads.
    python3 - "$WORK_DIR/catalogue-cover.png" <<'PY'
import binascii, pathlib, struct, sys, zlib

def chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", binascii.crc32(kind + data) & 0xffffffff)

# One opaque white RGBA pixel, with a filter byte before its four channels.
header = struct.pack(">IIBBBBB", 1, 1, 8, 6, 0, 0, 0)
image = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header)
image += chunk(b"IDAT", zlib.compress(b"\x00\xff\xff\xff\xff")) + chunk(b"IEND", b"")
pathlib.Path(sys.argv[1]).write_bytes(image)
PY
    cover_response="$(curl -sS -w $'\n%{http_code}' -H "Authorization: Bearer $ALICE_TOKEN" -F "file=@$WORK_DIR/catalogue-cover.png;type=image/png" "$BE_BASE/api/v1/media")"
    cover_status="${cover_response##*$'\n'}"
    cover_body="${cover_response%$'\n'*}"
    [ "$cover_status" = "200" ] || fail "BookWyrm catalogue cover upload failed with HTTP $cover_status: $cover_body"
    cover="$cover_body"
    cover_id="$(json_get "$cover" id)"
    payload="$(bookwyrm_catalogue_payload edition 'Locally authored paperback' "$authors" "$work_uri" "$cover_id")"
    edition="$(http_json POST "$BE_BASE/api/v1/discovery/native-objects" "$ALICE_TOKEN" 200 "$payload")"
    edition_uri="$(json_get "$edition" catalogue_record.id)"
    stock="$(bookwyrm_catalogue_stock_record Edition "$edition_uri")"
    json_assert "$stock" "data.get('title') == 'Locally authored paperback' and data.get('isbn13') == '9780140328721' and data.get('cover') is True and len(data.get('authors') or []) == 2 and set(data.get('authors') or []) == set($authors)" "Stock BookWyrm did not retain the edition metadata, authors and downloaded cover"
    [ "$(json_get "$stock" work)" = "$work_uri" ] || fail "Stock BookWyrm attached the edition to another work"

    payload="$(bookwyrm_catalogue_payload work 'Locally edited catalogue work' "$authors" '' '')"
    http_json PUT "$BE_BASE/api/v1/discovery/native-objects/$work_activity" "$ALICE_TOKEN" 200 "$payload" >/dev/null
    stock="$(bookwyrm_catalogue_stock_record Work "$work_uri" 1)"
    json_assert "$stock" "data.get('title') == 'Locally edited catalogue work' and len(data.get('authors') or []) == 2 and set(data.get('authors') or []) == set($authors)" "Stock BookWyrm did not refresh the edited work while preserving both authors"
    after="$(http_form GET "$BE_BASE/api/v1/accounts/verify_credentials" "$ALICE_TOKEN" 200)"
    [ "$(json_get "$before" statuses_count)" = "$(json_get "$after" statuses_count)" ] || fail "Catalogue authoring changed the author's timeline status count"
}

run_bookwyrm_smoke() {
    local webfinger actor work
    local be_credentials alice_ap_id alice_in_bookwyrm
    local relationship
    local be_to_bw_text be_to_bw_post be_to_bw_id be_to_bw_uri
    local native_text native_updated_text native_data native_uri work_uri edition_uri
    local be_native_id be_native_status
    local be_reply_text be_reply be_reply_id be_reply_uri
    local bw_comment_text bw_comment_data bw_comment_uri be_comment_id
    local private_text private_data private_uri be_private_id
    local be_report_text bw_report_text
    local browser_result browser_review_text

    ensure_bookwyrm_image
    log "Skipping upload transforms in this nested CT lane because unprivileged user namespaces are unavailable"
    write_be_secret skip_upload_filters_for_nested_matrix
    BE_CAPTURE_REQUEST_BODY_PATH="/inbox"
    GTS_CAPTURE_REQUEST_BODY_PATH="/user/reader/inbox"
    write_proxy_configs

    log "Creating isolated BookWyrm federation network"
    docker rm -f -v \
        "$BOOKWYRM_WORKER_CONTAINER" \
        "$BOOKWYRM_REDIS_BROKER_CONTAINER" \
        "$BOOKWYRM_REDIS_ACTIVITY_CONTAINER" \
        "$BOOKWYRM_DB_CONTAINER" \
        "$GTS_PROXY_CONTAINER" \
        "$GTS_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker network create "$NETWORK" >/dev/null
    prepare_smoke_tls

    log "Qualifying backend dependency closure before starting stock services"
    docker_run_mix "${PREFIX}-preflight-be" "mix compile --warnings-as-errors"

    log "Starting databases and stock BookWyrm"
    docker run -d \
        --name "$BE_DB_CONTAINER" \
        --hostname "$BE_DB_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$BE_DB_CONTAINER" \
        -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
        "$POSTGRES_IMAGE" >/dev/null
    start_bookwyrm_dependencies
    wait_postgres
    wait_bookwyrm_postgres
    prepare_database
    start_bookwyrm
    wait_bookwyrm
    create_bookwyrm_user
    start_bookwyrm_worker

    log "Proving BookWyrm WebFinger, actor, and native Work discovery"
    webfinger="$(http_form GET "$GTS_BASE/.well-known/webfinger?resource=acct:$GTS_USERNAME@$GTS_HOST" "" 200)"
    json_assert "$webfinger" \
        "data.get('subject') == 'acct:$GTS_USERNAME@$GTS_HOST' and any(item.get('href') == '$BOOKWYRM_ACTOR' for item in data.get('links', []))" \
        "BookWyrm WebFinger did not expose the canonical reader actor"
    actor="$(curl -fsS -H 'Accept: application/activity+json' "$GTS_BASE/user/$GTS_USERNAME")"
    json_assert "$actor" \
        "data.get('id') == '$BOOKWYRM_ACTOR' and data.get('type') == 'Person'" \
        "BookWyrm actor discovery did not return a Person"

    log "Migrating and starting Unfathomably"
    migrate_and_create_be_user alice "alice@$BE_HOST"
    start_be
    start_be_proxy
    wait_be
    ALICE_TOKEN="$(create_be_token alice)"
    be_credentials="$(http_form GET "$BE_BASE/api/v1/accounts/verify_credentials" "$ALICE_TOKEN" 200)"
    alice_ap_id="$(json_get "$be_credentials" pleroma.ap_id)"
    log "Unfathomably smoke account locked flag: $(json_get "$be_credentials" locked)"

    log "Following accounts in both directions using native BookWyrm relationships"
    alice_in_bookwyrm="$(resolve_alice_in_bookwyrm "$alice_ap_id")"
    [ "$alice_in_bookwyrm" = "$alice_ap_id" ] || fail "BookWyrm resolved the wrong Unfathomably actor"
    bookwyrm_shell "from bookwyrm import models; reader=models.User.objects.get(remote_id='$BOOKWYRM_ACTOR'); alice=models.User.objects.get(remote_id='$alice_ap_id'); models.UserFollowRequest.objects.get_or_create(user_subject=reader, user_object=alice)" >/dev/null

    GTS_ACCOUNT_ID="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" "$GTS_USERNAME@$GTS_HOST" "Unfathomably could not resolve the BookWyrm reader")"
    http_form POST "$BE_BASE/api/v1/accounts/$GTS_ACCOUNT_ID/follow" "$ALICE_TOKEN" 200 >/dev/null
    be_relationship_state="$(http_form GET "$BE_BASE/api/v1/accounts/relationships?id[]=$GTS_ACCOUNT_ID" "$ALICE_TOKEN" 200)"
    log "Unfathomably relationship state before acceptance poll: $be_relationship_state"

    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.UserFollows.objects.filter(user_subject__remote_id='$BOOKWYRM_ACTOR', user_object__remote_id='$alice_ap_id').count())" \
        1 "BookWyrm did not record its accepted follow of Unfathomably" \
        "from bookwyrm import models; import json; reader=models.User.objects.get(remote_id='$BOOKWYRM_ACTOR'); alice=models.User.objects.get(remote_id='$alice_ap_id'); print(json.dumps({'pending': list(models.UserFollowRequest.objects.filter(user_subject=reader, user_object=alice).values('id', 'remote_id')), 'accepted': list(models.UserFollows.objects.filter(user_subject=reader, user_object=alice).values('id', 'remote_id'))}))"
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.UserFollows.objects.filter(user_subject__remote_id='$alice_ap_id', user_object__remote_id='$BOOKWYRM_ACTOR').count())" \
        1 "BookWyrm did not accept Unfathomably's follow"
    relationship="$(poll_json_assert \
        "$BE_BASE/api/v1/accounts/relationships?id%5B%5D=$GTS_ACCOUNT_ID" \
        "$ALICE_TOKEN" \
        'len(data) == 1 and data[0].get("following") is True and data[0].get("followed_by") is True' \
        "Unfathomably did not record both BookWyrm relationship directions")"

    log "Resolving quiet local authors, work, edition and cover through stock BookWyrm"
    run_bookwyrm_catalogue_origination

    log "Creating a native Review and its compatibility Article in BookWyrm"
    native_text="BookWyrm native review $(basename "$WORK_DIR")"
    native_data="$(bookwyrm_value "import json; from bookwyrm import models; reader=models.User.objects.get(remote_id='$BOOKWYRM_ACTOR'); alice=models.User.objects.get(remote_id='$alice_ap_id'); work=models.Work(title='Alien federation work', last_edited_by=reader); work.save(broadcast=False); edition=models.Edition(title='Alien federation edition', parent_work=work, last_edited_by=reader); edition.save(broadcast=False); review=models.Review(user=reader, book=edition, name='Alien review', content='$native_text', rating=4.5, reading_status='read', privacy='public'); review.save(broadcast=False); review.mention_users.add(alice); review.save(created=True); print(json.dumps({'review': review.remote_id, 'work': work.remote_id, 'edition': edition.remote_id}))")"
    native_uri="$(json_get "$native_data" review)"
    work_uri="$(json_get "$native_data" work)"
    edition_uri="$(json_get "$native_data" edition)"

    work="$(curl -fsS -H 'Accept: application/activity+json' "${GTS_BASE}${work_uri#https://$GTS_HOST}")"
    json_assert "$work" \
        "data.get('id') == '$work_uri' and data.get('type') == 'Work'" \
        "BookWyrm did not expose its Work in native ActivityPub form"
    be_native_id="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" "$native_text" "Unfathomably did not receive the BookWyrm Review")"
    be_native_status="$(http_form GET "$BE_BASE/api/v1/statuses/$be_native_id" "$ALICE_TOKEN" 200)"
    json_assert "$be_native_status" \
        "data.get('uri') == '$native_uri' and data.get('account', {}).get('statuses_count') == 1 and data.get('pleroma', {}).get('native', {}).get('type') == 'Review' and data.get('pleroma', {}).get('native', {}).get('class') == 'status' and data.get('pleroma', {}).get('native', {}).get('controls') == ['open'] and str(data.get('pleroma', {}).get('native', {}).get('fields', {}).get('rating')) in ['4.5', '4.50'] and data.get('pleroma', {}).get('native', {}).get('fields', {}).get('in_reply_to_book') == '$edition_uri'" \
        "Unfathomably did not preserve and classify BookWyrm Review metadata: $be_native_status"

    #
    # BookWyrm intentionally ignores unrelated top-level Notes. A reply to an
    # existing native status is one of its documented compatibility forms, so
    # use that real acceptance path to prove Unfathomably-to-BookWyrm state.
    #
    log "Delivering an Unfathomably reply into native BookWyrm state"
    be_to_bw_text="Unfathomably to BookWyrm $(basename "$WORK_DIR")"
    be_to_bw_post="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$be_to_bw_text" \
        "in_reply_to_id=$be_native_id" \
        'visibility=public')"
    be_to_bw_id="$(json_get "$be_to_bw_post" id)"
    be_to_bw_uri="$(json_get "$be_to_bw_post" uri)"
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.Status.objects.filter(remote_id='$be_to_bw_uri', deleted=False, reply_parent__remote_id='$native_uri').count())" \
        1 "BookWyrm did not retain the Unfathomably reply"

    log "Updating the native Review"
    native_updated_text="$native_text updated"
    bookwyrm_shell "from django.utils import timezone; from bookwyrm import models; review=models.Status.objects.select_subclasses().get(remote_id='$native_uri'); review.content='$native_updated_text'; review.edited_date=timezone.now(); review.save()" >/dev/null
    poll_json_assert \
        "$BE_BASE/api/v1/statuses/$be_native_id" \
        "$ALICE_TOKEN" \
        "'$native_updated_text' in (data.get('content') or '')" \
        "Unfathomably did not apply the BookWyrm Review Update" >/dev/null

    log "Building the current Unfathomably FE for the native reader workflow"
    write_bookwyrm_browser_driver
    native_workflow_prepare_frontend \
        "$BOOKWYRM_FE_ROOT" \
        "$BOOKWYRM_FE_BUILD_ROOT" \
        "$BOOKWYRM_FE_DIST"
    native_workflow_write_gateway \
        "$BOOKWYRM_FE_CONFIG" \
        "$BE_PROXY_CONTAINER" \
        "$BE_HOST"
    native_workflow_start_frontend \
        "$BOOKWYRM_FE_CONTAINER" \
        "$NETWORK" \
        "$BOOKWYRM_FE_DIST" \
        "$BOOKWYRM_FE_CONFIG"
    native_workflow_wait_frontend "$BOOKWYRM_FE_CONTAINER"

    log "Tracking and reviewing the stock BookWyrm edition through the visible reader workflow"
    browser_review_text="Browser review $(basename "$WORK_DIR")"
    browser_result="$(native_workflow_run_browser \
        "$NETWORK" \
        "http://$BOOKWYRM_FE_CONTAINER:8080" \
        "$BOOKWYRM_BROWSER_DRIVER" \
        "$BOOKWYRM_PLAYWRIGHT_VERSION" \
        "mcr.microsoft.com/playwright:v${BOOKWYRM_PLAYWRIGHT_VERSION}-noble" \
        -e "BOOKWYRM_TOKEN=$ALICE_TOKEN" \
        -e "BOOKWYRM_BOOK_URI=$edition_uri" \
        -e 'BOOKWYRM_BOOK_TITLE=Alien federation edition' \
        -e "BOOKWYRM_REVIEW_TEXT=$browser_review_text")"
    json_assert "$browser_result" \
        'data.get("created", {}).get("id") and data.get("statusCountBefore") is not None and data.get("concurrencyStatuses") == [200, 409] and len(data.get("expectedHttpErrors") or []) == 1 and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "The BookWyrm reader workflow did not complete cleanly in the browser"
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.Review.objects.filter(user__remote_id='$alice_ap_id', content__contains='$browser_review_text', deleted=False, book__remote_id='$edition_uri').count())" \
        1 "BookWyrm did not retain the review published through the visible Unfathomably workflow"

    log "Testing Likes and Undo Likes in both directions"
    http_form POST "$BE_BASE/api/v1/statuses/$be_native_id/favourite" "$ALICE_TOKEN" 200 >/dev/null
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.Favorite.objects.filter(user__remote_id='$alice_ap_id', status__remote_id='$native_uri').count())" \
        1 "BookWyrm did not receive Unfathomably's Like"
    http_form POST "$BE_BASE/api/v1/statuses/$be_native_id/unfavourite" "$ALICE_TOKEN" 200 >/dev/null
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.Favorite.objects.filter(user__remote_id='$alice_ap_id', status__remote_id='$native_uri').count())" \
        0 "BookWyrm did not receive Unfathomably's Undo Like"

    bookwyrm_shell "from bookwyrm import models; reader=models.User.objects.get(remote_id='$BOOKWYRM_ACTOR'); status=models.Status.objects.get(remote_id='$be_to_bw_uri'); models.Favorite.objects.get_or_create(user=reader, status=status)" >/dev/null
    poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$be_to_bw_id" \
        'int(data.get("favourites_count") or 0) == 1' \
        "Unfathomably did not receive BookWyrm's Like"
    bookwyrm_shell "from bookwyrm import models; models.Favorite.objects.get(user__remote_id='$BOOKWYRM_ACTOR', status__remote_id='$be_to_bw_uri').delete()" >/dev/null
    poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$be_to_bw_id" \
        'int(data.get("favourites_count") or 0) == 0' \
        "Unfathomably did not receive BookWyrm's Undo Like"

    log "Testing replies and reply Deletes in both directions"
    be_reply_text="Unfathomably reply to BookWyrm $(basename "$WORK_DIR")"
    be_reply="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$be_reply_text" \
        "in_reply_to_id=$be_native_id")"
    be_reply_id="$(json_get "$be_reply" id)"
    be_reply_uri="$(json_get "$be_reply" uri)"
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.Status.objects.filter(remote_id='$be_reply_uri', deleted=False, reply_parent__remote_id='$native_uri').count())" \
        1 "BookWyrm did not retain Unfathomably's reply"
    http_form DELETE "$BE_BASE/api/v1/statuses/$be_reply_id" "$ALICE_TOKEN" 200 >/dev/null
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.Status.objects.filter(remote_id='$be_reply_uri', deleted=True).count())" \
        1 "BookWyrm did not tombstone Unfathomably's deleted reply"

    bw_comment_text="BookWyrm native comment $(basename "$WORK_DIR")"
    bw_comment_data="$(bookwyrm_value "import json; from bookwyrm import models; reader=models.User.objects.get(remote_id='$BOOKWYRM_ACTOR'); alice=models.User.objects.get(remote_id='$alice_ap_id'); parent=models.Status.objects.get(remote_id='$be_to_bw_uri'); edition=models.Edition.objects.get(remote_id='$edition_uri'); comment=models.Comment(user=reader, book=edition, reply_parent=parent, content='$bw_comment_text', reading_status='reading', progress=12, progress_mode='PG', privacy='public'); comment.save(broadcast=False); comment.mention_users.add(alice); comment.save(created=True); print(json.dumps({'comment': comment.remote_id}))")"
    bw_comment_uri="$(json_get "$bw_comment_data" comment)"
    poll_context_status_by_text "$BE_BASE" "$ALICE_TOKEN" "$be_to_bw_id" "$bw_comment_text" \
        "Unfathomably did not receive the native BookWyrm Comment"
    be_comment_id="$(resolve_status_id "$BE_BASE" "$ALICE_TOKEN" "$bw_comment_uri" "Unfathomably could not resolve the BookWyrm Comment")"
    bookwyrm_shell "from bookwyrm import models; models.Status.objects.select_subclasses().get(remote_id='$bw_comment_uri').delete()" >/dev/null
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$be_comment_id" \
        "Unfathomably retained the deleted BookWyrm Comment"

    log "Testing follower-only privacy outside public caches"
    private_text="BookWyrm follower-only review $(basename "$WORK_DIR")"
    private_data="$(bookwyrm_value "import json; from bookwyrm import models; reader=models.User.objects.get(remote_id='$BOOKWYRM_ACTOR'); alice=models.User.objects.get(remote_id='$alice_ap_id'); edition=models.Edition.objects.get(remote_id='$edition_uri'); review=models.Review(user=reader, book=edition, name='Restricted review', content='$private_text', rating=3.5, privacy='followers'); review.save(broadcast=False); review.mention_users.add(alice); review.save(created=True); print(json.dumps({'review': review.remote_id}))")"
    private_uri="$(json_get "$private_data" review)"
    be_private_id="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" "$private_text" "Unfathomably follower did not receive the restricted BookWyrm Review")"
    assert_public_timeline_missing "$private_text"
    bookwyrm_shell "from bookwyrm import models; models.Status.objects.select_subclasses().get(remote_id='$private_uri').delete()" >/dev/null
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$be_private_id" \
        "Unfathomably retained the deleted restricted BookWyrm Review"

    log "Testing federated moderation reports in both directions"
    be_report_text="Unfathomably report to BookWyrm $(basename "$WORK_DIR")"
    http_form POST "$BE_BASE/api/v1/reports" "$ALICE_TOKEN" 200 \
        "account_id=$GTS_ACCOUNT_ID" \
        "status_ids[]=$be_native_id" \
        "comment=$be_report_text" \
        'forward=true' >/dev/null
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.Report.objects.filter(note__contains='$be_report_text').count())" \
        1 "BookWyrm did not receive Unfathomably's federated report"

    bw_report_text="BookWyrm report to Unfathomably $(basename "$WORK_DIR")"
    bookwyrm_shell "from bookwyrm import models; reader=models.User.objects.get(remote_id='$BOOKWYRM_ACTOR'); alice=models.User.objects.get(remote_id='$alice_ap_id'); report=models.Report(user=reader, reported_user=alice, note='$bw_report_text', allow_broadcast=True); report.save()" >/dev/null
    poll_be_report_by_text "$bw_report_text" \
        "Unfathomably did not receive BookWyrm's federated report"

    log "Testing status Deletes"
    http_form DELETE "$BE_BASE/api/v1/statuses/$be_to_bw_id" "$ALICE_TOKEN" 200 >/dev/null
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.Status.objects.filter(remote_id='$be_to_bw_uri', deleted=True).count())" \
        1 "BookWyrm retained the deleted Unfathomably status"
    bookwyrm_shell "from bookwyrm import models; models.Status.objects.select_subclasses().get(remote_id='$native_uri').delete()" >/dev/null
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$be_native_id" \
        "Unfathomably retained the deleted BookWyrm Review"

    log "Unfollowing accounts in both directions"
    bookwyrm_shell "from bookwyrm import models; models.UserFollows.objects.get(user_subject__remote_id='$BOOKWYRM_ACTOR', user_object__remote_id='$alice_ap_id').delete()" >/dev/null
    http_form POST "$BE_BASE/api/v1/accounts/$GTS_ACCOUNT_ID/unfollow" "$ALICE_TOKEN" 200 >/dev/null
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.UserFollows.objects.filter(user_subject__remote_id='$alice_ap_id', user_object__remote_id='$BOOKWYRM_ACTOR').count())" \
        0 "BookWyrm retained Unfathomably's undone follow"
    poll_json_assert \
        "$BE_BASE/api/v1/accounts/relationships?id%5B%5D=$GTS_ACCOUNT_ID" \
        "$ALICE_TOKEN" \
        'len(data) == 1 and data[0].get("following") is False and data[0].get("followed_by") is False' \
        "Unfathomably retained a BookWyrm follow after both Undo activities" >/dev/null

    log "Testing Blocks and Undo Blocks in both directions"
    http_form POST "$BE_BASE/api/v1/accounts/$GTS_ACCOUNT_ID/block" "$ALICE_TOKEN" 200 >/dev/null
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.UserBlocks.objects.filter(user_subject__remote_id='$alice_ap_id', user_object__remote_id='$BOOKWYRM_ACTOR').count())" \
        1 "BookWyrm did not receive Unfathomably's Block"
    http_form POST "$BE_BASE/api/v1/accounts/$GTS_ACCOUNT_ID/unblock" "$ALICE_TOKEN" 200 >/dev/null
    poll_bookwyrm_value \
        "from bookwyrm import models; print(models.UserBlocks.objects.filter(user_subject__remote_id='$alice_ap_id', user_object__remote_id='$BOOKWYRM_ACTOR').count())" \
        0 "BookWyrm did not receive Unfathomably's Undo Block"

    bookwyrm_shell "from bookwyrm import models; reader=models.User.objects.get(remote_id='$BOOKWYRM_ACTOR'); alice=models.User.objects.get(remote_id='$alice_ap_id'); models.UserBlocks.objects.get_or_create(user_subject=reader, user_object=alice)" >/dev/null
    poll_json_assert \
        "$BE_BASE/api/v1/accounts/relationships?id%5B%5D=$GTS_ACCOUNT_ID" \
        "$ALICE_TOKEN" \
        'len(data) == 1 and data[0].get("blocked_by") is True' \
        "Unfathomably did not record BookWyrm's Block" >/dev/null
    bookwyrm_shell "from bookwyrm import models; models.UserBlocks.objects.get(user_subject__remote_id='$BOOKWYRM_ACTOR', user_object__remote_id='$alice_ap_id').delete()" >/dev/null
    poll_json_assert \
        "$BE_BASE/api/v1/accounts/relationships?id%5B%5D=$GTS_ACCOUNT_ID" \
        "$ALICE_TOKEN" \
        'len(data) == 1 and data[0].get("blocked_by") is False' \
        "Unfathomably did not clear BookWyrm's Undo Block" >/dev/null

    check_logs "$BE_CONTAINER" Unfathomably
    check_logs "$GTS_CONTAINER" BookWyrm
    check_logs "$BOOKWYRM_WORKER_CONTAINER" "BookWyrm worker"

    cat <<EOF

BookWyrm federation smoke passed.

Covered against stock BookWyrm:
* supported: WebFinger, Person actor discovery, and canonical HTTPS identifiers
* supported: account follows, accepts, unfollows, and cleanup in both directions
* supported: standard Note reply ingestion into native BookWyrm state
* supported: native Review plus Article fallback semantic deduplication
* supported: Work discovery and preserved Review rating, reading state, and inReplyToBook vocabulary
* supported: Review Update and timestamped lifecycle handling
* supported: Likes and Undo Likes in both directions
* supported: replies and reply Deletes in both directions
* supported: status Deletes in both directions
* supported: follower-only delivery without public timeline leakage
* supported: Blocks and Undo Blocks in both directions
* supported: federated moderation reports are received in both directions
* supported: UI metadata classifies Review as a native status with only the honest open control
* supported: a real browser resolves a stock edition, tracks shelf and progress state without publishing extra statuses, publishes one review retained as native BookWyrm state, and removes the shelf entry
* not_supported: BookWyrm does not expose Group-specific follow or group-unfollow semantics
* not_supported: BookWyrm does not receive a durable signal that a remote server defederated it
NATIVE_WORKFLOW_RESULT platform=bookwyrm wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed
NATIVE_LIFECYCLE_RESULT platform=bookwyrm streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed
NATIVE_ORIGINATION_RESULT platform=bookwyrm local_authoring=passed stock_application_state=passed lifecycle=passed
NATIVE_CATALOGUE_RESULT platform=bookwyrm pull=passed explicit_refresh=passed coauthors=passed edition_parent=passed cover_download=passed quiet=passed inbox_propagation=not_tested cover_upload_filters=not_tested_nested_userns
EOF
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    run_bookwyrm_smoke
fi

# end of build_scripts/unfathomably-bookwyrm-smoke.sh
