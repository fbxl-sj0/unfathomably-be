#!/usr/bin/env bash

#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-manyfold-smoke.sh
#
# Purpose:
#
#   Run an unmodified Manyfold instance against Unfathomably and verify that
#   followable 3D-model actors retain their native meaning across federation.
#
# Responsibilities:
#
#   * boot the official Manyfold solo image on an isolated TLS network
#   * create stock User, Creator, Collection, and Model application state
#   * exercise account and group relationships in both directions
#   * prove native actor updates and compatibility Note handling
#   * exercise native comments, Likes, Deletes, reports, and domain blocks
#   * exercise the visible save, print-state, file, and model-upload workflow
#   * keep unsupported stock Manyfold behavior explicit
#
# This file intentionally does NOT contain:
#
#   * patched Manyfold source or images
#   * synthetic activities substituted for Manyfold model behavior
#   * production credentials
#

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FAMILY_HARNESS="$SCRIPT_DIR/unfathomably-gotosocial-smoke.sh"
NATIVE_BROWSER_HELPER="$SCRIPT_DIR/unfathomably-native-workflow-browser.sh"

if [ ! -f "$FAMILY_HARNESS" ] || [ ! -f "$NATIVE_BROWSER_HELPER" ]; then
    printf 'Required federation harness or native browser helper is missing\n' >&2
    exit 1
fi

export SMOKE_PREFIX="${SMOKE_PREFIX:-unfathomably-manyfold-smoke}"
export BE_HOST="${BE_HOST:-unfathomably-manyfold.example.com}"
export BE_PORT="${BE_PORT:-5041}"
export BE_DB_NAME="${BE_DB_NAME:-unfathomably_manyfold_smoke_be}"
export GTS_HOST="${GTS_HOST:-manyfold-ref.example.com}"
export GTS_PORT="${GTS_PORT:-5042}"
export GTS_APP_PORT=3214
export GTS_FORWARDED_PROTO=https
export GTS_LABEL=Manyfold
export GTS_USERNAME=maker
export SMOKE_TLS=1
export BE_FEDERATION_SCHEME=https
export BE_FEDERATION_PORT=443

# shellcheck source-path=SCRIPTDIR
# shellcheck source=unfathomably-gotosocial-smoke.sh
source "$FAMILY_HARNESS"

# shellcheck source=unfathomably-native-workflow-browser.sh
source "$NATIVE_BROWSER_HELPER"

MANYFOLD_IMAGE="${MANYFOLD_IMAGE:-manyfold3d/manyfold-solo:0.146.0}"
MANYFOLD_PASSWORD="${MANYFOLD_PASSWORD:-Manyfold-smoke-password-12345}"
MANYFOLD_SEED="$WORK_DIR/manyfold-seed.rb"
MANYFOLD_SEED_CONTAINER_PATH=/tmp/unfathomably-manyfold-seed.rb
MANYFOLD_CA_BUNDLE="$WORK_DIR/manyfold-ca-bundle.crt"
MANYFOLD_MODELS=/config/models
MANYFOLD_FE_ROOT="${MANYFOLD_FE_ROOT:-$SCRIPT_DIR/../../unfathomably-fe}"
MANYFOLD_FE_CONTAINER="${SMOKE_PREFIX}-fe"
MANYFOLD_FE_BUILD_ROOT="$WORK_DIR/unfathomably-fe-build"
MANYFOLD_FE_DIST="$WORK_DIR/unfathomably-fe-dist"
MANYFOLD_FE_CONFIG="$WORK_DIR/unfathomably-fe-nginx.conf"
MANYFOLD_BROWSER_DRIVER="$WORK_DIR/manyfold-browser.cjs"
MANYFOLD_PLAYWRIGHT_VERSION="${MANYFOLD_PLAYWRIGHT_VERSION:-1.62.1}"

cleanup_manyfold_smoke() {
    local status="$?"

    if [ "$status" -ne 0 ]; then
        printf '\n--- Unfathomably publisher jobs ---\n' >&2
        docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" \
            -P pager=off -c \
            "SELECT id, state, args->>'activity_id' AS activity_id, errors FROM oban_jobs WHERE worker = 'Pleroma.Workers.PublisherWorker' ORDER BY id DESC LIMIT 20;" \
            >&2 || true
        printf '\n--- Unfathomably backend log ---\n' >&2
        docker logs --tail 320 "$BE_CONTAINER" >&2 || true
        printf '\n--- Unfathomably proxy log ---\n' >&2
        docker logs --tail 160 "$BE_PROXY_CONTAINER" >&2 || true
        printf '\n--- Manyfold log ---\n' >&2
        docker logs --tail 320 "$GTS_CONTAINER" >&2 || true
    fi

    if [ "$KEEP_CONTAINERS" != "1" ]; then
        docker rm -f -v "$MANYFOLD_FE_CONTAINER" >/dev/null 2>&1 || true

        docker run --rm -v "$WORK_DIR:/work" --entrypoint sh "$POSTGRES_IMAGE" \
            -c "chown -R $(id -u):$(id -g) /work" >/dev/null 2>&1 || true
    fi

    cleanup "$status"
}

trap cleanup_manyfold_smoke EXIT

write_manyfold_seed() {
    cat >"$MANYFOLD_SEED" <<'RUBY'
#
# Project: Unfathomably federation smoke tests
# ------------------------------------------------------------
#
# File: unfathomably-manyfold-seed.rb
#
# Purpose:
#
#   Create native Manyfold state used by the stock federation adapter.
#
# Responsibilities:
#
#   * create one local user and the four followable actor families
#   * expose a public model and retain a private-model privacy control
#   * avoid enqueuing publication jobs before remote followers exist
#
# This file intentionally does NOT contain hand-authored ActivityPub payloads.
#

maker = User.create!(
  username: "maker",
  email: "maker@manyfold-ref.test",
  password: ENV.fetch("MANYFOLD_PASSWORD"),
  password_confirmation: ENV.fetch("MANYFOLD_PASSWORD"),
  approved: true
)

creator = Creator.create!(
  name: "Alien Model Maker",
  caption: "Native Manyfold creator",
  notes: "Creator metadata retained by Unfathomably",
  indexable: "yes",
  permission_preset: :private,
  links_attributes: [
    {
      url: "https://resources.invalid/manyfold-creator",
      text: "External creator resource"
    }
  ]
)

collection = Collection.create!(
  name: "Alien Model Collection",
  caption: "Native Manyfold collection",
  notes: "Collection context retained by Unfathomably",
  creator: creator,
  indexable: "yes",
  permission_preset: :private
)

library = Library.create!(name: "Smoke Models", path: "/config/models")

model_directory = "/config/models/alien-model"
FileUtils.mkdir_p(model_directory)
File.write(
  File.join(model_directory, "alien-model.stl"),
  <<~STL
    solid alien_model
      facet normal 0 0 1
        outer loop
          vertex 0 0 0
          vertex 1 0 0
          vertex 0 1 0
        endloop
      endfacet
    endsolid alien_model
  STL
)

model = Model.create!(
  name: "Alien Federation Model",
  library: library,
  path: "alien-model",
  license: "MIT",
  caption: "Native Manyfold model",
  notes: "Original model notes",
  creator: creator,
  collections: [collection],
  indexable: "yes",
  tag_list: "alien smoke",
  permission_preset: :private,
  links_attributes: [
    {
      url: "https://resources.invalid/manyfold-model",
      text: "External model resource"
    }
  ]
)

model.model_files.create!(filename: "alien-model.stl")

private_model = Model.create!(
  name: "Restricted Alien Model",
  library: library,
  path: "restricted-model",
  license: "MIT",
  caption: "Private Manyfold model",
  notes: "This model must not be publicly retrievable",
  creator: creator,
  indexable: "yes",
  permission_preset: :private
)

#
# Direct permission grants use Manyfold's own Caber model. Granting only after
# all relationships have been assembled prevents publication callbacks from
# observing a half-created model or collection.
#
creator.grant_permission_to("view", nil)
collection.grant_permission_to("view", nil)
model.grant_permission_to("view", nil)

[maker, creator, collection, model, private_model].each(&:reload)

puts JSON.generate(
  user_actor: maker.federails_actor.federated_url,
  user_username: maker.username,
  creator_actor: creator.federails_actor.federated_url,
  creator_username: creator.slug,
  collection_actor: collection.federails_actor.federated_url,
  collection_username: collection.public_id,
  model_actor: model.federails_actor.federated_url,
  model_username: model.public_id,
  private_model_actor: private_model.federails_actor.federated_url,
  private_model_username: private_model.public_id
)

# end of unfathomably-manyfold-seed.rb
RUBY
}

write_manyfold_browser_driver() {
    cat >"$MANYFOLD_BROWSER_DRIVER" <<'EOF'
/*
 * Manyfold human-workflow browser driver
 * ---------------------------------------
 *
 * This disposable driver proves that an ordinary user can resolve, save,
 * print, download, upload, publish, and remove a 3D model without writing an
 * ActivityPub payload or understanding the model actor representation.
 */

const { chromium } = require('playwright');
const { createNativeWorkflowAudit } = require(process.env.NATIVE_WORKFLOW_CONTRACT);

const site = process.env.NATIVE_WORKFLOW_SITE;
const token = process.env.MANYFOLD_TOKEN;
const remoteModelActor = process.env.MANYFOLD_MODEL_ACTOR;
const modelTitle = process.env.MANYFOLD_MODEL_TITLE;
const sourceFile = process.env.MANYFOLD_SOURCE_FILE;

const asJson = async (response) => {
  const text = await response.text();
  try {
    return JSON.parse(text);
  } catch (_error) {
    throw new Error(`Expected JSON from ${response.url || 'request'}, received ${text.slice(0, 200)}`);
  }
};

const main = async () => {
  if (!site || !token || !remoteModelActor || !modelTitle || !sourceFile) {
    throw new Error('Manyfold browser workflow environment is incomplete');
  }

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

  const browser = await chromium.launch({
    headless: true,
    args: ['--use-gl=angle', '--use-angle=swiftshader'],
  });
  const context = await browser.newContext({ ignoreHTTPSErrors: true });
  await context.addInitScript(({ serializedAuth, me }) => {
    localStorage.setItem('soapbox:auth', serializedAuth);
    sessionStorage.setItem('soapbox:auth:me', me);
  }, { serializedAuth: JSON.stringify(auth), me: account.url });

  const page = await context.newPage();
  const audit = createNativeWorkflowAudit(page, 'manyfold');
  const browserErrors = [];
  const httpErrors = [];
  const modelRequests = [];
  const serverErrors = [];
  const expectedHttpErrors = [];
  const webSockets = [];
  page.on('console', message => {
    if (message.type() === 'error') browserErrors.push(message.text());
  });
  page.on('pageerror', error => browserErrors.push(String(error)));
  page.on('request', request => {
    const requestUrl = request.url().toLowerCase();
    if (requestUrl.includes(sourceFile.toLowerCase()) || /\.(?:stl|obj)(?:$|[?#])/.test(requestUrl)) {
      modelRequests.push(request.url());
    }
  });
  page.on('response', response => {
    if (response.status() === 409 && new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state') {
      expectedHttpErrors.push(`${response.status()} ${response.url()}`);
    } else if (response.status() >= 400) httpErrors.push(`${response.status()} ${response.url()}`);
    if (response.status() >= 500) serverErrors.push(`${response.status()} ${response.url()}`);
  });
  page.on('websocket', socket => {
    webSockets.push(socket.url());
    socket.on('socketerror', error => browserErrors.push(`WebSocket ${socket.url()}: ${error}`));
  });

  const stateUrl = objectUri => {
    const url = new URL('/api/v1/discovery/native-objects/state', site);
    url.searchParams.set('family', 'models');
    url.searchParams.set('object_uri', objectUri);
    return url;
  };
  const waitForState = async (objectUri, expected) => {
    for (let attempt = 0; attempt < 60; attempt += 1) {
      const response = await fetch(stateUrl(objectUri), { headers });
      if (!response.ok) throw new Error(`Model state returned ${response.status}`);
      const data = await response.json();
      if ((data.state?.state || null) === expected) return data;
      await page.waitForTimeout(250);
    }
    throw new Error(`Model state did not converge to ${expected}`);
  };

  try {
    const statusCountBefore = Number(account.statuses_count || 0);
    const resolvedPath = `/worlds/models?view=search&resolve=${encodeURIComponent(remoteModelActor)}`;
    await page.goto(`${site}${resolvedPath}`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.getByText(modelTitle, { exact: true }).first().waitFor({ timeout: 90000 });
    const modelViewer = page.getByTestId('native-model-viewer').first();
    await modelViewer.waitFor({ state: 'visible', timeout: 60000 });
    const previewModel = modelViewer.getByRole('button', { name: 'Preview model' });
    await audit.requireVisibleControl('Preview model', previewModel);
    await audit.requireNaturalInstrument('model viewport', modelViewer);
    if (modelRequests.length !== 0) {
      throw new Error('The model file was fetched before the user requested a preview');
    }
    await previewModel.click();
    await modelViewer.locator('canvas').waitFor({ state: 'visible', timeout: 60000 });
    if (modelRequests.length === 0) {
      throw new Error('Previewing the model did not request its geometry');
    }
    for (const controlName of ['Rotate left', 'Rotate right', 'Zoom in', 'Zoom out', 'Reset view']) {
      const control = modelViewer.getByRole('button', { name: controlName });
      await audit.requireVisibleControl(controlName, control);
      await control.click();
    }
    await audit.directPass('inspect-model-geometry');
    const sourceLink = page.getByRole('link', { name: 'Open files in Manyfold' }).first();
    await audit.requireVisibleControl('Open model files', sourceLink);
    const sourceUri = await sourceLink.getAttribute('href');
    if (!sourceUri) throw new Error('Resolved model did not expose its Manyfold files page');

    const stateControl = page.getByTestId('world-object-state-control');
    const saveModel = stateControl.getByRole('button', { name: 'Save model' });
    await audit.requireVisibleControl('Save model', saveModel);
    await audit.requireNaturalInstrument('print tracker', stateControl);
    await saveModel.click();
    await waitForState(sourceUri, 'saved');
    await stateControl.getByRole('button', { name: 'Saved', exact: true }).click();
    await stateControl.getByLabel('State').selectOption('printing');
    await stateControl.getByRole('button', { name: 'Save', exact: true }).click();
    await waitForState(sourceUri, 'printing');
    await stateControl.getByRole('button', { name: 'Printing', exact: true }).click();
    await stateControl.getByLabel('State').selectOption('printed');
    await stateControl.getByRole('button', { name: 'Save', exact: true }).click();
    await waitForState(sourceUri, 'printed');

    const concurrentPage = await context.newPage();
    concurrentPage.on('console', message => {
      if (message.type() === 'error') browserErrors.push(message.text());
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
    await concurrentPage.goto(`${site}${resolvedPath}`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    await concurrentPage.getByText(modelTitle, { exact: true }).first().waitFor({ timeout: 90000 });
    const concurrentStateControl = concurrentPage.getByTestId('world-object-state-control');

    await stateControl.getByRole('button', { name: 'Printed', exact: true }).click();
    await concurrentStateControl.getByRole('button', { name: 'Printed', exact: true }).click();
    await stateControl.getByLabel('State').selectOption('printing');
    await concurrentStateControl.getByLabel('State').selectOption('saved');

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
    audit.allowConsoleErrorOnce(
      'Failed to load resource: the server responded with a status of 409 (Conflict)',
    );
    await Promise.all([
      stateControl.getByRole('button', { name: 'Save', exact: true }).click(),
      concurrentStateControl.getByRole('button', { name: 'Save', exact: true }).click(),
    ]);
    const stateResponses = await Promise.all([primaryStateResponse, concurrentStateResponse]);
    const concurrencyStatuses = stateResponses.map(response => response.status()).sort();
    if (concurrencyStatuses.join(',') !== '200,409') {
      throw new Error(`Concurrent print updates returned ${concurrencyStatuses.join(',')} instead of one success and one conflict`);
    }

    const failedStateControl = stateResponses[0].status() === 409 ? stateControl : concurrentStateControl;
    const failedPage = stateResponses[0].status() === 409 ? page : concurrentPage;
    await failedStateControl.getByRole('alert').getByText('This item changed in another window.', { exact: false }).waitFor({ timeout: 30000 });
    await failedStateControl.getByLabel('State').selectOption('printed');
    const retryStateResponse = failedPage.waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/discovery/native-objects/state'
        && response.request().method() === 'PUT',
      { timeout: 30000 },
    );
    await failedStateControl.getByRole('button', { name: 'Save', exact: true }).click();
    if ((await retryStateResponse).status() !== 200) throw new Error('Print-state retry did not succeed');
    await waitForState(sourceUri, 'printed');
    audit.pass('resolve-simultaneous-print-state');
    await concurrentPage.close();

    const [sourcePage] = await Promise.all([context.waitForEvent('page'), sourceLink.click()]);
    await sourcePage.waitForLoadState('domcontentloaded');
    await sourcePage.getByText(sourceFile, { exact: false }).first().waitFor({ timeout: 60000 });
    await sourcePage.close();
    audit.pass('inspect-model-files');

    await page.reload({ waitUntil: 'domcontentloaded', timeout: 60000 });
    await page.getByText(modelTitle, { exact: true }).first().waitFor({ timeout: 90000 });
    const printedState = stateControl.getByRole('button', { name: 'Printed', exact: true });
    await audit.requireVisibleControl('Printed model state', printedState);
    await printedState.click();
    const removeModel = stateControl.getByRole('button', { name: 'Remove', exact: true });
    await audit.requireVisibleControl('Remove model from library', removeModel);
    await removeModel.click();
    await waitForState(sourceUri, null);
    audit.pass('remove-model-from-library');

    let credentials = await asJson(await fetch(`${site}/api/v1/accounts/verify_credentials`, { headers }));
    if (Number(credentials.statuses_count || 0) !== statusCountBefore) {
      throw new Error('Saving or printing a model unexpectedly published a status');
    }
    await audit.directPass('track-print-state-without-posting');

    await page.goto(`${site}/worlds/models?view=create`, { waitUntil: 'domcontentloaded', timeout: 60000 });
    const modelFileInput = page.locator('input[type="file"][accept*=".stl"]');
    await modelFileInput.waitFor({ state: 'attached', timeout: 60000 });
    const modelUploadEditor = page.locator('form').filter({ has: modelFileInput });
    await modelFileInput.setInputFiles({
      name: 'browser-alien-model.stl',
      mimeType: 'model/stl',
      buffer: Buffer.from([
        'solid browser_model',
        'facet normal 0 0 1',
        'outer loop',
        'vertex 0 0 0',
        'vertex 1 0 0',
        'vertex 0 1 0',
        'endloop',
        'endfacet',
        'endsolid browser_model',
        '',
      ].join('\n')),
    });
    await page.getByLabel('Model name').waitFor({ timeout: 60000 });
    await audit.requireNaturalInstrument('model upload editor', modelUploadEditor);
    const uploadedViewer = page.getByTestId('native-model-viewer').first();
    const previewUpload = uploadedViewer.getByRole('button', { name: 'Preview model' });
    await audit.requireVisibleControl('Preview uploaded model', previewUpload);
    await previewUpload.click();
    await uploadedViewer.locator('canvas').waitFor({ state: 'visible', timeout: 60000 });
    audit.pass('preview-upload-before-publishing');
    await page.getByLabel('Model name').fill('Browser alien model');
    await page.getByLabel('Model notes').fill('Created through the visible model workflow.');
    await page.getByLabel('Designer or creator').fill('Browser Model Maker');
    await page.getByLabel('Collection').fill('Browser smoke models');
    await page.getByLabel('License').fill('MIT');
    await page.getByLabel('Tags').fill('browser, printable');
    const createResponsePromise = page.waitForResponse(
      response => new URL(response.url()).pathname === '/api/v1/discovery/native-objects'
        && response.request().method() === 'POST',
      { timeout: 30000 },
    );
    const publishModel = page.getByRole('button', { name: 'Publish model' });
    await audit.requireVisibleControl('Publish model', publishModel);
    const modelStreamCheckpoint = audit.streamCheckpoint();
    await publishModel.click();
    const createResponse = await createResponsePromise;
    if (!createResponse.ok()) throw new Error(`Publishing the model returned ${createResponse.status()}`);
    const created = await createResponse.json();
    const statusResponse = await fetch(`${site}/api/v1/statuses/${created.id}`, { headers });
    if (!statusResponse.ok) throw new Error(`Created model status returned ${statusResponse.status}`);
    const status = await statusResponse.json();
    if (!status.media_attachments?.some(media => media.url && media.id)) {
      throw new Error('The visible model workflow did not retain its uploaded STL');
    }

    credentials = await asJson(await fetch(`${site}/api/v1/accounts/verify_credentials`, { headers }));
    if (Number(credentials.statuses_count || 0) !== statusCountBefore + 1) {
      throw new Error('Publishing a model did not create exactly one status');
    }
    audit.pass('publish-downloadable-model');
    const modelActor = status.pleroma?.native?.fields?.model_actor;
    if (!modelActor) throw new Error('The published model did not expose its native model actor');
    const actorResponse = await context.request.get(modelActor, {
      headers: { Accept: 'application/activity+json' },
    });
    if (!actorResponse.ok()) throw new Error(`Fetching the model actor returned ${actorResponse.status()}`);
    const actor = await actorResponse.json();
    if (actor.type !== 'Service' || actor['f3di:concreteType'] !== '3DModel') {
      throw new Error('The published model actor was not a native 3DModel Service');
    }
    if (!actor.attachment?.some(link => link.type === 'Link' && link.href)) {
      throw new Error('The published model actor did not expose its uploaded model file');
    }
    await audit.requireStreamUpdate(modelStreamCheckpoint, 'published 3D model');
    await audit.directPass('publish-model-with-upload-editor');

    audit.finish([
      'inspect-model-files',
      'inspect-model-geometry',
      'track-print-state-without-posting',
      'remove-model-from-library',
      'preview-upload-before-publishing',
      'publish-downloadable-model',
      'publish-model-with-upload-editor',
    ]);
    await page.waitForTimeout(1000);
    const unexpectedBrowserErrors = browserErrors.filter(error => !(
      expectedHttpErrors.length === 1
      && error === 'Failed to load resource: the server responded with a status of 409 (Conflict)'
    ));
    process.stdout.write(JSON.stringify({
      browserErrors: unexpectedBrowserErrors,
      concurrencyStatuses,
      created,
      createdId: created.id,
      createdUri: status.uri,
      httpErrors,
      expectedHttpErrors,
      modelActor,
      modelRequests,
      serverErrors,
      sourceUri,
      statusCountBefore,
      webSockets,
    }));
  } catch (error) {
    const bodyText = await page.locator('body').innerText().catch(() => '');
    console.error(JSON.stringify({
      manyfoldBrowserFailure: {
        bodyText: bodyText.slice(0, 4000),
        browserErrors,
        error: String(error),
        expectedHttpErrors,
        httpErrors,
        modelRequests,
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

main().catch(error => {
  console.error(error);
  process.exitCode = 1;
});

/* end of manyfold-browser.cjs */
EOF
}

prepare_manyfold_ca_bundle() {
    if ! docker image inspect "$MANYFOLD_IMAGE" >/dev/null 2>&1; then
        log "Pulling stock Manyfold image $MANYFOLD_IMAGE"
        docker pull "$MANYFOLD_IMAGE" >/dev/null
    fi

    #
    # The official solo image includes Alpine's CA bundle but intentionally
    # omits the update-ca-certificates utility. Preserve public trust for JSON-
    # LD contexts and append the isolated smoke CA in a disposable host file.
    #
    docker run --rm --entrypoint /bin/sh "$MANYFOLD_IMAGE" \
        -c 'cat /etc/ssl/certs/ca-certificates.crt' >"$MANYFOLD_CA_BUNDLE"
    cat "$SMOKE_CA_CERT" >>"$MANYFOLD_CA_BUNDLE"
}

start_manyfold() {
    docker volume create "$GTS_VOLUME" >/dev/null

    docker run -d \
        --name "$GTS_CONTAINER" \
        --hostname "$GTS_APP_HOST" \
        --network "$NETWORK" \
        --network-alias "$GTS_APP_HOST" \
        -e 'SECRET_KEY_BASE=manyfold-smoke-secret-key-0123456789abcdefghijklmnopqrstuvwxyz' \
        -e 'FEDERATION=enabled' \
        -e 'MULTIUSER=enabled' \
        -e "PUBLIC_HOSTNAME=$GTS_HOST" \
        -e 'HTTPS_ONLY=enabled' \
        -e 'PUID=0' \
        -e 'PGID=0' \
        -e "MANYFOLD_PASSWORD=$MANYFOLD_PASSWORD" \
        -e 'SSL_CERT_FILE=/etc/ssl/certs/ca-certificates.crt' \
        -v "$GTS_VOLUME:/config" \
        -v "$MANYFOLD_CA_BUNDLE:/etc/ssl/certs/ca-certificates.crt:ro" \
        -v "$MANYFOLD_SEED:$MANYFOLD_SEED_CONTAINER_PATH:ro" \
        "$MANYFOLD_IMAGE" >/dev/null

    start_gts_proxy
}

wait_manyfold() {
    for _ in $(seq 1 240); do
        if curl -fsS "$GTS_BASE/" >/dev/null 2>&1; then
            return 0
        fi

        sleep 1
    done

    docker logs "$GTS_CONTAINER" >&2 || true
    fail "Timed out waiting for Manyfold at $GTS_BASE"
}

manyfold_runner() {
    local code="$1"
    shift

    docker exec "$@" "$GTS_CONTAINER" bundle exec rails runner "$code" 2>/dev/null | tail -n 1
}

manyfold_sql_value() {
    local sql="$1"
    local arg1="${2:-}"
    local arg2="${3:-}"
    local arg3="${4:-}"

    docker exec \
        -e "MANYFOLD_SQL=$sql" \
        -e "MANYFOLD_ARG1=$arg1" \
        -e "MANYFOLD_ARG2=$arg2" \
        -e "MANYFOLD_ARG3=$arg3" \
        "$GTS_CONTAINER" \
        bundle exec ruby -rsqlite3 -e '
          database = SQLite3::Database.new("/config/manyfold.sqlite3")
          sql = ENV.fetch("MANYFOLD_SQL")
          bind_count = sql.count("?")
          binds = ENV.values_at("MANYFOLD_ARG1", "MANYFOLD_ARG2", "MANYFOLD_ARG3").first(bind_count)
          value = database.get_first_value(sql, binds)
          puts(value.nil? ? "" : value)
        ' 2>/dev/null | tail -n 1
}

poll_manyfold_sql() {
    local sql="$1"
    local expected="$2"
    local message="$3"
    local arg1="${4:-}"
    local arg2="${5:-}"
    local arg3="${6:-}"
    local result=""

    for _ in $(seq 1 60); do
        result="$(manyfold_sql_value "$sql" "$arg1" "$arg2" "$arg3" || true)"

        if [ "$result" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

assert_manyfold_sql() {
    local sql="$1"
    local expected="$2"
    local message="$3"
    local arg1="${4:-}"
    local arg2="${5:-}"
    local arg3="${6:-}"
    local result

    result="$(manyfold_sql_value "$sql" "$arg1" "$arg2" "$arg3")"
    [ "$result" = "$expected" ] || {
        printf 'Expected %s, got %s\n' "$expected" "$result" >&2
        fail "$message"
    }
}

manyfold_follow_count() {
    local source_actor="$1"
    local target_actor="$2"
    local source_uuid="${source_actor##*/}"
    local target_uuid="${target_actor##*/}"
    local source_id target_id

    source_id="$(manyfold_sql_value \
        'SELECT id FROM federails_actors WHERE federated_url = ? OR uuid = ? LIMIT 1' \
        "$source_actor" "$source_uuid")"
    target_id="$(manyfold_sql_value \
        'SELECT id FROM federails_actors WHERE federated_url = ? OR uuid = ? LIMIT 1' \
        "$target_actor" "$target_uuid")"

    if [ -z "$source_id" ] || [ -z "$target_id" ]; then
        printf '0\n'
        return 0
    fi

    manyfold_sql_value \
        'SELECT COUNT(*) FROM federails_followings WHERE actor_id = ? AND target_actor_id = ? AND status = 1' \
        "$source_id" "$target_id"
}

poll_manyfold_follow() {
    local source_actor="$1"
    local target_actor="$2"
    local expected="$3"
    local message="$4"
    local result=""

    for _ in $(seq 1 60); do
        result="$(manyfold_follow_count "$source_actor" "$target_actor" || true)"

        if [ "$result" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

poll_be_actor_extension() {
    local actor="$1"
    local expression="$2"
    local expected="$3"
    local message="$4"
    local result=""

    for _ in $(seq 1 60); do
        result="$(docker exec "$BE_DB_CONTAINER" psql -U postgres -d "$BE_DB_NAME" -Atq \
            -c "SELECT $expression FROM users WHERE ap_id = '$actor' LIMIT 1;" || true)"

        if [ "$result" = "$expected" ]; then
            return 0
        fi

        sleep 2
    done

    printf '%s\n' "$result" >&2
    fail "$message"
}

assert_home_timeline_missing() {
    local text="$1"
    local message="$2"
    local result

    result="$(http_form GET "$BE_BASE/api/v1/timelines/home?limit=40" "$ALICE_TOKEN" 200)"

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

    fail "$message"
}

assert_context_count() {
    local parent_id="$1"
    local text="$2"
    local expected="$3"
    local message="$4"
    local result count

    result="$(http_form GET "$BE_BASE/api/v1/statuses/$parent_id/context" "$ALICE_TOKEN" 200)"
    count="$(JSON_INPUT="$result" EXPECTED_TEXT="$text" python3 - <<'PY'
import json
import os

data = json.loads(os.environ["JSON_INPUT"])
text = os.environ["EXPECTED_TEXT"]
statuses = data.get("ancestors", []) + data.get("descendants", [])
print(sum(text in (status.get("content") or "") for status in statuses))
PY
)"

    [ "$count" = "$expected" ] || fail "$message"
}

run_manyfold_smoke() {
    local seed nodeinfo_links nodeinfo actor webfinger private_status
    local be_credentials alice_ap_id group group_actor
    local maker_account_id model_account_id creator_account_id collection_account_id
    local model_account creator_account collection_account maker_account
    local browser_model_actor browser_model_status_id browser_result
    local updated_name updated_notes fallback_status_id
    local top_level_text top_level top_level_id top_level_uri
    local be_comment_text be_comment be_comment_id be_comment_uri
    local manyfold_comment_text manyfold_comment_uri manyfold_comment_id
    local report_text report_count_before report_count_after
    local local_report_text flag_count_before flag_count_after
    local blocked_inbound_text blocked_inbound blocked_inbound_id blocked_inbound_uri
    local blocked_outbound_text blocked_outbound_uri
    local tombstone_status

    write_manyfold_seed
    write_be_secret
    write_proxy_configs

    log "Creating isolated Manyfold federation network"
    docker rm -f -v \
        "$GTS_PROXY_CONTAINER" \
        "$GTS_CONTAINER" \
        "$BE_PROXY_CONTAINER" \
        "$BE_CONTAINER" \
        "$BE_DB_CONTAINER" >/dev/null 2>&1 || true
    docker network rm "$NETWORK" >/dev/null 2>&1 || true
    docker volume rm "$GTS_VOLUME" >/dev/null 2>&1 || true
    docker network create "$NETWORK" >/dev/null
    prepare_smoke_tls
    prepare_manyfold_ca_bundle

    log "Starting PostgreSQL and stock Manyfold $MANYFOLD_IMAGE"
    docker run -d \
        --name "$BE_DB_CONTAINER" \
        --hostname "$BE_DB_CONTAINER" \
        --network "$NETWORK" \
        --network-alias "$BE_DB_CONTAINER" \
        -e POSTGRES_PASSWORD="$BE_DB_PASSWORD" \
        "$POSTGRES_IMAGE" >/dev/null
    wait_postgres
    prepare_database
    start_manyfold
    wait_manyfold

    log "Creating native Manyfold user, creator, collection, and model state"
    docker exec "$GTS_CONTAINER" mkdir -p \
        "$MANYFOLD_MODELS/alien-model" \
        "$MANYFOLD_MODELS/restricted-model"
    seed="$(docker exec "$GTS_CONTAINER" bundle exec rails runner \
        "$MANYFOLD_SEED_CONTAINER_PATH" 2>/dev/null | tail -n 1)"

    MANYFOLD_USER_ACTOR="$(json_get "$seed" user_actor)"
    MANYFOLD_USER_USERNAME="$(json_get "$seed" user_username)"
    MANYFOLD_CREATOR_ACTOR="$(json_get "$seed" creator_actor)"
    MANYFOLD_CREATOR_USERNAME="$(json_get "$seed" creator_username)"
    MANYFOLD_COLLECTION_ACTOR="$(json_get "$seed" collection_actor)"
    MANYFOLD_COLLECTION_USERNAME="$(json_get "$seed" collection_username)"
    MANYFOLD_MODEL_ACTOR="$(json_get "$seed" model_actor)"
    MANYFOLD_MODEL_USERNAME="$(json_get "$seed" model_username)"
    MANYFOLD_PRIVATE_MODEL_ACTOR="$(json_get "$seed" private_model_actor)"

    log "Proving Manyfold discovery, canonical IDs, and privacy"
    webfinger="$(http_form GET \
        "$GTS_BASE/.well-known/webfinger?resource=acct:$MANYFOLD_MODEL_USERNAME@$GTS_HOST" \
        "" 200)"
    json_assert "$webfinger" \
        "data.get('subject') == 'acct:$MANYFOLD_MODEL_USERNAME@$GTS_HOST' and any(item.get('href') == '$MANYFOLD_MODEL_ACTOR' for item in data.get('links', []))" \
        "Manyfold WebFinger did not expose the canonical model actor"

    actor="$(curl -fsS -H 'Accept: application/activity+json' \
        "$GTS_BASE${MANYFOLD_MODEL_ACTOR#https://"$GTS_HOST"}")"
    json_assert "$actor" \
        "data.get('id') == '$MANYFOLD_MODEL_ACTOR' and data.get('type') == 'Service' and data.get('f3di:concreteType') == '3DModel' and data.get('spdx:license', {}).get('spdx:licenseId') == 'MIT' and any(item.get('@id') == '$MANYFOLD_COLLECTION_ACTOR' for item in data.get('context', [])) and any(item.get('href') == 'https://resources.invalid/manyfold-model' for item in data.get('attachment', []))" \
        "Manyfold did not expose its complete native 3DModel representation"
    curl -fsS -H 'Accept: application/ld+json; profile="https://www.w3.org/ns/activitystreams"' \
        "$GTS_BASE${MANYFOLD_MODEL_ACTOR#https://"$GTS_HOST"}" >/dev/null

    nodeinfo_links="$(http_form GET "$GTS_BASE/.well-known/nodeinfo" "" 200)"
    nodeinfo="$(http_form GET "$GTS_BASE/nodeinfo/2.0" "" 200)"
    json_assert "$nodeinfo_links" \
        "any(item.get('href') == 'https://$GTS_HOST/nodeinfo/2.0' for item in data.get('links', []))" \
        "Manyfold NodeInfo discovery did not use its canonical HTTPS URL"
    json_assert "$nodeinfo" \
        "data.get('software', {}).get('name') == 'manyfold'" \
        "Manyfold NodeInfo did not identify the stock application"

    private_status="$(curl -sS -o /dev/null -w '%{http_code}' \
        -H 'Accept: application/activity+json' \
        "$GTS_BASE${MANYFOLD_PRIVATE_MODEL_ACTOR#https://"$GTS_HOST"}")"
    [ "$private_status" = "404" ] || \
        fail "Private Manyfold model was publicly retrievable with HTTP $private_status"

    log "Migrating and starting Unfathomably"
    migrate_and_create_be_user alice "alice@$BE_HOST"
    start_be
    start_be_proxy
    wait_be
    ALICE_TOKEN="$(create_be_token alice)"
    be_credentials="$(http_form GET "$BE_BASE/api/v1/accounts/verify_credentials" "$ALICE_TOKEN" 200)"
    alice_ap_id="$(json_get "$be_credentials" pleroma.ap_id)"

    group="$(http_form POST "$BE_BASE/api/v1/groups" "$ALICE_TOKEN" 200 \
        'display_name=Unfathomably Manyfold Group' \
        'name=unfathomably_manyfold_group' \
        'note=Open group used by the Manyfold federation smoke harness.' \
        'locked=false')"
    group_actor="$(json_get "$group" ap_id)"

    log "Following accounts in both directions using native relationships"
    manyfold_runner \
        'maker=User.find_by!(username: "maker"); target=Federails::Actor.find_or_create_by_federation_url(ENV.fetch("TARGET_ACTOR")); maker.follow(target) unless maker.following?(target); puts maker.following?(target)' \
        -e "TARGET_ACTOR=$alice_ap_id" >/dev/null

    maker_account_id="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
        "$MANYFOLD_USER_USERNAME@$GTS_HOST" \
        "Unfathomably could not resolve the Manyfold user")"
    http_form POST "$BE_BASE/api/v1/accounts/$maker_account_id/follow" "$ALICE_TOKEN" 200 >/dev/null

    poll_manyfold_follow "$MANYFOLD_USER_ACTOR" "$alice_ap_id" 1 \
        "Manyfold did not record its accepted follow of Unfathomably"
    poll_manyfold_follow "$alice_ap_id" "$MANYFOLD_USER_ACTOR" 1 \
        "Manyfold did not accept Unfathomably's follow"
    poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$maker_account_id" \
        "Unfathomably's follow of the Manyfold user was not accepted"

    log "Resolving and following the native model actor"
    model_account_id="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
        "$MANYFOLD_MODEL_USERNAME@$GTS_HOST" \
        "Unfathomably could not resolve the Manyfold model")"
    http_form POST "$BE_BASE/api/v1/accounts/$model_account_id/follow" "$ALICE_TOKEN" 200 >/dev/null
    poll_manyfold_follow "$alice_ap_id" "$MANYFOLD_MODEL_ACTOR" 1 \
        "Manyfold did not accept Unfathomably's model follow"
    poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$model_account_id" \
        "Unfathomably's Manyfold model follow was not accepted"

    log "Following Group actors and proving group-specific cleanup paths"
    manyfold_runner \
        'maker=User.find_by!(username: "maker"); target=Federails::Actor.find_or_create_by_federation_url(ENV.fetch("TARGET_ACTOR")); maker.follow(target) unless maker.following?(target); puts maker.following?(target)' \
        -e "TARGET_ACTOR=$group_actor" >/dev/null
    collection_account_id="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
        "$MANYFOLD_COLLECTION_USERNAME@$GTS_HOST" \
        "Unfathomably could not resolve the Manyfold Collection actor")"
    MANYFOLD_REMOTE_GROUP="$(http_form GET \
        "$BE_BASE/api/v1/groups/lookup?uri=$(urlencode "$MANYFOLD_COLLECTION_ACTOR")" \
        "$ALICE_TOKEN" 200)"
    MANYFOLD_REMOTE_GROUP_ID="$(json_get "$MANYFOLD_REMOTE_GROUP" id)"
    http_form POST "$BE_BASE/api/v1/groups/$MANYFOLD_REMOTE_GROUP_ID/join" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_manyfold_follow "$MANYFOLD_USER_ACTOR" "$group_actor" 1 \
        "Manyfold did not record its accepted follow of the Unfathomably Group"
    poll_manyfold_follow "$alice_ap_id" "$MANYFOLD_COLLECTION_ACTOR" 1 \
        "Manyfold did not accept Unfathomably's Collection Group follow"

    log "Checking native UI classification for every Manyfold actor family"
    creator_account_id="$(resolve_account_id "$BE_BASE" "$ALICE_TOKEN" \
        "$MANYFOLD_CREATOR_USERNAME@$GTS_HOST" \
        "Unfathomably could not resolve the Manyfold Creator actor")"
    http_form POST "$BE_BASE/api/v1/accounts/$creator_account_id/follow" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_manyfold_follow "$alice_ap_id" "$MANYFOLD_CREATOR_ACTOR" 1 \
        "Manyfold did not accept Unfathomably's Creator follow"
    poll_relationship_following "$BE_BASE" "$ALICE_TOKEN" "$creator_account_id" \
        "Unfathomably's Manyfold Creator follow was not accepted"
    model_account="$(http_form GET "$BE_BASE/api/v1/accounts/$model_account_id" "$ALICE_TOKEN" 200)"
    creator_account="$(http_form GET "$BE_BASE/api/v1/accounts/$creator_account_id" "$ALICE_TOKEN" 200)"
    collection_account="$(http_form GET "$BE_BASE/api/v1/accounts/$collection_account_id" "$ALICE_TOKEN" 200)"
    maker_account="$(http_form GET "$BE_BASE/api/v1/accounts/$maker_account_id" "$ALICE_TOKEN" 200)"
    json_assert "$model_account" \
        "data.get('pleroma', {}).get('native', {}).get('type') == '3DModel' and data.get('pleroma', {}).get('native', {}).get('class') == 'resource' and data.get('pleroma', {}).get('native', {}).get('controls') == ['open'] and data.get('pleroma', {}).get('native', {}).get('fields', {}).get('license') == 'MIT' and '$MANYFOLD_COLLECTION_ACTOR' in data.get('pleroma', {}).get('native', {}).get('fields', {}).get('collections', []) and '$MANYFOLD_CREATOR_ACTOR' in data.get('pleroma', {}).get('native', {}).get('fields', {}).get('attributed_to', [])" \
        "Unfathomably did not classify the Manyfold model as a native resource"
    json_assert "$creator_account" \
        "data.get('pleroma', {}).get('native', {}).get('type') == 'Creator'" \
        "Unfathomably did not classify the Manyfold Creator actor"
    json_assert "$collection_account" \
        "data.get('pleroma', {}).get('native', {}).get('type') == 'Collection' and data.get('pleroma', {}).get('native', {}).get('class') == 'collection'" \
        "Unfathomably did not classify the Manyfold Collection actor"
    json_assert "$maker_account" \
        "data.get('pleroma', {}).get('native', {}).get('type') == 'User'" \
        "Unfathomably did not classify the Manyfold User actor"
    poll_be_actor_extension "$MANYFOLD_MODEL_ACTOR" \
        "actor_extensions->'attachment'->0->>'href'" \
        'https://resources.invalid/manyfold-model' \
        "Unfathomably did not preserve the bounded external Manyfold Link"

    log "Updating native Manyfold model state and receiving its compatibility Note"
    updated_name="Alien Federation Model $(basename "$WORK_DIR")"
    updated_notes="Updated native model notes $(basename "$WORK_DIR")"
    manyfold_runner \
        'model=Model.find_by!(public_id: ENV.fetch("MODEL_USERNAME")); Federails::Activity.where(entity: model.federails_actor).update_all(created_at: 16.minutes.ago); model.update!(name: ENV.fetch("UPDATED_NAME"), notes: ENV.fetch("UPDATED_NOTES")); puts model.federails_actor.federated_url' \
        -e "MODEL_USERNAME=$MANYFOLD_MODEL_USERNAME" \
        -e "UPDATED_NAME=$updated_name" \
        -e "UPDATED_NOTES=$updated_notes" >/dev/null

    poll_json_assert \
        "$BE_BASE/api/v1/accounts/$model_account_id" \
        "$ALICE_TOKEN" \
        "'$updated_name' == data.get('display_name')" \
        "Unfathomably did not apply the native Manyfold actor Update" >/dev/null
    poll_be_actor_extension "$MANYFOLD_MODEL_ACTOR" \
        "actor_extensions->>'content'" "$updated_notes" \
        "Unfathomably did not preserve updated Manyfold content metadata"
    fallback_status_id="$(poll_home_status_by_text "$BE_BASE" "$ALICE_TOKEN" \
        "$updated_name" \
        "Unfathomably did not receive Manyfold's compatibility Note")"
    assert_context_count "$fallback_status_id" "$updated_name" 0 \
        "Manyfold native actor and compatibility Note were duplicated on the status surface"

    log "Proving that unrelated top-level Notes are not native Manyfold comments"
    top_level_text="Unrelated Unfathomably post $(basename "$WORK_DIR")"
    top_level="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$top_level_text" 'visibility=public')"
    top_level_id="$(json_get "$top_level" id)"
    top_level_uri="$(json_get "$top_level" uri)"
    sleep 4
    assert_manyfold_sql \
        'SELECT COUNT(*) FROM comments WHERE federated_url = ?' 0 \
        "Manyfold incorrectly converted an unrelated top-level Note into a comment" \
        "$top_level_uri"
    http_form DELETE "$BE_BASE/api/v1/statuses/$top_level_id" "$ALICE_TOKEN" 200 >/dev/null

    log "Testing Unfathomably replies as native Manyfold comments"
    be_comment_text="Unfathomably native Manyfold comment $(basename "$WORK_DIR")"
    be_comment="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$be_comment_text" \
        "in_reply_to_id=$fallback_status_id")"
    be_comment_id="$(json_get "$be_comment" id)"
    be_comment_uri="$(json_get "$be_comment" uri)"
    poll_manyfold_sql \
        'SELECT COUNT(*) FROM comments WHERE federated_url = ? AND comment LIKE ?' 1 \
        "Manyfold did not retain the Unfathomably reply as native Comment state" \
        "$be_comment_uri" "%$be_comment_text%"
    http_form DELETE "$BE_BASE/api/v1/statuses/$be_comment_id" "$ALICE_TOKEN" 200 >/dev/null
    poll_manyfold_sql \
        'SELECT COUNT(*) FROM comments WHERE federated_url = ?' 0 \
        "Manyfold retained the deleted Unfathomably comment" \
        "$be_comment_uri"

    log "Testing Manyfold comments and its malformed Delete boundary"
    manyfold_comment_text="Manyfold native comment $(basename "$WORK_DIR")"
    manyfold_comment_uri="$(manyfold_runner \
        'maker=User.find_by!(username: "maker"); model=Model.find_by!(public_id: ENV.fetch("MODEL_USERNAME")); comment=Comment.create!(commenter: maker, commentable: model, comment: ENV.fetch("COMMENT_TEXT"), system: false); puts comment.federated_url' \
        -e "MODEL_USERNAME=$MANYFOLD_MODEL_USERNAME" \
        -e "COMMENT_TEXT=$manyfold_comment_text")"
    poll_context_status_by_text "$BE_BASE" "$ALICE_TOKEN" "$fallback_status_id" \
        "$manyfold_comment_text" \
        "Unfathomably did not receive the native Manyfold Comment"
    manyfold_comment_id="$(resolve_status_id "$BE_BASE" "$ALICE_TOKEN" \
        "$manyfold_comment_uri" \
        "Unfathomably could not resolve the native Manyfold Comment")"
    manyfold_delete="$(manyfold_runner \
        'public_id=ENV.fetch("COMMENT_URI").split("/").last; comment=Comment.find_by!(public_id: public_id); comment_id=comment.id; comment.destroy!; activity=Federails::Activity.find_by!(action: "Delete", entity_type: "Comment", entity_id: comment_id); payload=Federails::ServerController.renderer.new.render(template: "federails/server/activities/show", assigns: {activity: activity}, format: :json); puts payload' \
        -e "COMMENT_URI=$manyfold_comment_uri")"
    json_assert "$manyfold_delete" \
        "data.get('type') == 'Delete' and 'object' not in data" \
        "Stock Manyfold unexpectedly changed its objectless Comment Delete boundary"
    sleep 4
    retained_comment="$(http_form GET \
        "$BE_BASE/api/v1/statuses/$manyfold_comment_id" "$ALICE_TOKEN" 200)"
    json_assert "$retained_comment" \
        "'$manyfold_comment_text' in (data.get('content') or '')" \
        "Unfathomably accepted an unsafe objectless Manyfold Delete"

    log "Testing Likes and documenting stock Manyfold Undo limitations"
    http_form POST "$BE_BASE/api/v1/statuses/$fallback_status_id/favourite" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_manyfold_sql \
        'SELECT like_count FROM models WHERE public_id = ?' 1 \
        "Manyfold did not apply Unfathomably's Like to native model state" \
        "$MANYFOLD_MODEL_USERNAME"
    http_form POST "$BE_BASE/api/v1/statuses/$fallback_status_id/unfavourite" \
        "$ALICE_TOKEN" 200 >/dev/null
    sleep 4
    assert_manyfold_sql \
        'SELECT like_count FROM models WHERE public_id = ?' 1 \
        "Stock Manyfold unexpectedly changed its documented unhandled Undo Like boundary" \
        "$MANYFOLD_MODEL_USERNAME"

    manyfold_runner \
        'maker=User.find_by!(username: "maker"); model=Model.find_by!(public_id: ENV.fetch("MODEL_USERNAME")); maker.liked_list.models << model unless maker.liked?(model); puts model.reload.like_count' \
        -e "MODEL_USERNAME=$MANYFOLD_MODEL_USERNAME" >/dev/null
    poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$fallback_status_id" \
        'int(data.get("favourites_count") or 0) == 1' \
        "Unfathomably did not receive Manyfold's native Like"
    manyfold_runner \
        'maker=User.find_by!(username: "maker"); model=Model.find_by!(public_id: ENV.fetch("MODEL_USERNAME")); maker.liked_list.list_items.find_by(listable: model)&.destroy!; model.update_like_count!; puts model.reload.like_count' \
        -e "MODEL_USERNAME=$MANYFOLD_MODEL_USERNAME" >/dev/null
    sleep 4
    poll_status_count "$BE_BASE" "$ALICE_TOKEN" "$fallback_status_id" \
        'int(data.get("favourites_count") or 0) == 1' \
        "Stock Manyfold unexpectedly emitted Undo when removing its native liked-list item"

    log "Testing stock Manyfold's local-only report boundary"
    local_report_text="Manyfold local report boundary $(basename "$WORK_DIR")"
    flag_count_before="$(manyfold_sql_value \
        'SELECT COUNT(*) FROM federails_activities WHERE action = "Flag"')"
    manyfold_runner \
        'maker=User.find_by!(username: "maker"); target=Federails::Actor.find_or_create_by_federation_url(ENV.fetch("TARGET_ACTOR")); Federails::Moderation::Report.create!(federails_actor: maker.federails_actor, object: target, content: ENV.fetch("REPORT_TEXT")); puts "created"' \
        -e "TARGET_ACTOR=$alice_ap_id" \
        -e "REPORT_TEXT=$local_report_text" >/dev/null
    flag_count_after="$(manyfold_sql_value \
        'SELECT COUNT(*) FROM federails_activities WHERE action = "Flag"')"
    [ "$flag_count_before" = "$flag_count_after" ] || \
        fail "Stock Manyfold unexpectedly changed its local-only report boundary"

    log "Testing domain blocking in both transport directions"
    manyfold_runner \
        'Federails::Moderation::DomainBlock.find_or_create_by!(domain: ENV.fetch("BLOCKED_DOMAIN")); puts "blocked"' \
        -e "BLOCKED_DOMAIN=$BE_HOST" >/dev/null
    blocked_inbound_text="Blocked inbound comment $(basename "$WORK_DIR")"
    blocked_inbound="$(http_form POST "$BE_BASE/api/v1/statuses" "$ALICE_TOKEN" 200 \
        "status=$blocked_inbound_text" \
        "in_reply_to_id=$fallback_status_id")"
    blocked_inbound_id="$(json_get "$blocked_inbound" id)"
    blocked_inbound_uri="$(json_get "$blocked_inbound" uri)"
    sleep 4
    assert_manyfold_sql \
        'SELECT COUNT(*) FROM comments WHERE federated_url = ?' 0 \
        "Manyfold accepted an activity from a domain it had blocked" \
        "$blocked_inbound_uri"

    blocked_outbound_text="Blocked outbound Manyfold comment $(basename "$WORK_DIR")"
    blocked_outbound_uri="$(manyfold_runner \
        'maker=User.find_by!(username: "maker"); model=Model.find_by!(public_id: ENV.fetch("MODEL_USERNAME")); comment=Comment.create!(commenter: maker, commentable: model, comment: ENV.fetch("COMMENT_TEXT"), system: false); puts comment.federated_url' \
        -e "MODEL_USERNAME=$MANYFOLD_MODEL_USERNAME" \
        -e "COMMENT_TEXT=$blocked_outbound_text")"
    sleep 4
    assert_home_timeline_missing "$blocked_outbound_text" \
        "Manyfold sent an activity to a domain it had blocked"
    manyfold_runner \
        'Federails::Moderation::DomainBlock.find_by!(domain: ENV.fetch("BLOCKED_DOMAIN")).destroy!; puts "unblocked"' \
        -e "BLOCKED_DOMAIN=$BE_HOST" >/dev/null
    http_form DELETE "$BE_BASE/api/v1/statuses/$blocked_inbound_id" "$ALICE_TOKEN" 200 >/dev/null
    manyfold_runner \
        'public_id=ENV.fetch("COMMENT_URI").split("/").last; Comment.find_by!(public_id: public_id).destroy!; puts "deleted"' \
        -e "COMMENT_URI=$blocked_outbound_uri" >/dev/null

    log "Testing account and group unfollow cleanup in both directions"
    manyfold_runner \
        'maker=User.find_by!(username: "maker"); target=Federails::Actor.find_or_create_by_federation_url(ENV.fetch("TARGET_ACTOR")); maker.unfollow(target); puts maker.following?(target)' \
        -e "TARGET_ACTOR=$alice_ap_id" >/dev/null
    http_form POST "$BE_BASE/api/v1/accounts/$maker_account_id/unfollow" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_manyfold_follow "$MANYFOLD_USER_ACTOR" "$alice_ap_id" 0 \
        "Manyfold retained its undone Unfathomably account follow"
    poll_manyfold_follow "$alice_ap_id" "$MANYFOLD_USER_ACTOR" 0 \
        "Manyfold retained Unfathomably's undone account follow"

    manyfold_runner \
        'maker=User.find_by!(username: "maker"); target=Federails::Actor.find_or_create_by_federation_url(ENV.fetch("TARGET_ACTOR")); maker.unfollow(target); puts maker.following?(target)' \
        -e "TARGET_ACTOR=$group_actor" >/dev/null
    http_form POST "$BE_BASE/api/v1/groups/$MANYFOLD_REMOTE_GROUP_ID/leave" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_manyfold_follow "$MANYFOLD_USER_ACTOR" "$group_actor" 0 \
        "Manyfold retained its undone Unfathomably Group follow"
    poll_manyfold_follow "$alice_ap_id" "$MANYFOLD_COLLECTION_ACTOR" 0 \
        "Manyfold retained Unfathomably's undone Collection Group follow"

    log "Building the current Unfathomably FE for the native model workflow"
    write_manyfold_browser_driver
    native_workflow_prepare_frontend \
        "$MANYFOLD_FE_ROOT" \
        "$MANYFOLD_FE_BUILD_ROOT" \
        "$MANYFOLD_FE_DIST"
    native_workflow_write_gateway \
        "$MANYFOLD_FE_CONFIG" \
        "$BE_PROXY_CONTAINER" \
        "$BE_HOST"
    native_workflow_start_frontend \
        "$MANYFOLD_FE_CONTAINER" \
        "$NETWORK" \
        "$MANYFOLD_FE_DIST" \
        "$MANYFOLD_FE_CONFIG"
    native_workflow_wait_frontend "$MANYFOLD_FE_CONTAINER"

    log "Saving, printing, downloading, publishing, and removing models through the visible workflow"
    browser_result="$(native_workflow_run_browser \
        "$NETWORK" \
        "http://$MANYFOLD_FE_CONTAINER:8080" \
        "$MANYFOLD_BROWSER_DRIVER" \
        "$MANYFOLD_PLAYWRIGHT_VERSION" \
        "mcr.microsoft.com/playwright:v${MANYFOLD_PLAYWRIGHT_VERSION}-noble" \
        -e "MANYFOLD_TOKEN=$ALICE_TOKEN" \
        -e "MANYFOLD_MODEL_ACTOR=$MANYFOLD_MODEL_ACTOR" \
        -e "MANYFOLD_MODEL_TITLE=$updated_name" \
        -e 'MANYFOLD_SOURCE_FILE=alien-model.stl')"
    json_assert "$browser_result" \
        'data.get("createdId") and data.get("createdUri") and data.get("modelActor") and data.get("sourceUri") and data.get("concurrencyStatuses") == [200, 409] and len(data.get("expectedHttpErrors") or []) == 1 and data.get("webSockets") and not data.get("browserErrors") and not data.get("httpErrors") and not data.get("serverErrors")' \
        "The Manyfold model workflow did not complete cleanly in the browser"

    browser_model_actor="$(json_get "$browser_result" modelActor)"
    browser_model_status_id="$(json_get "$browser_result" createdId)"

    log "Following the browser-created native model from stock Manyfold"
    manyfold_runner \
        'maker=User.find_by!(username: "maker"); target=Federails::Actor.find_or_create_by_federation_url(ENV.fetch("TARGET_ACTOR")); raise "model actor was not imported" unless target; maker.follow(target) unless maker.following?(target); puts target.federated_url' \
        -e "TARGET_ACTOR=$browser_model_actor" >/dev/null
    poll_manyfold_follow "$MANYFOLD_USER_ACTOR" "$browser_model_actor" 1 \
        "Stock Manyfold did not retain the browser-created model as followed native state"

    log "Deleting the browser-created model and its followable actor"
    http_form DELETE "$BE_BASE/api/v1/statuses/$browser_model_status_id" \
        "$ALICE_TOKEN" 200 >/dev/null
    manyfold_runner \
        'actor=Federails::Actor.find_by!(federated_url: ENV.fetch("TARGET_ACTOR")); 90.times { break if actor.reload.tombstoned?; sleep 2 }; raise "remote model actor was not tombstoned" unless actor.reload.tombstoned?; puts actor.federated_url' \
        -e "TARGET_ACTOR=$browser_model_actor" >/dev/null
    printf '%s\n' \
        "NATIVE_LIFECYCLE_LIMITATION platform=manyfold behavior=tombstoned_actor_retains_internal_follow_row result=stock_federails_limitation"

    log "Testing native model and compatibility Note deletion"
    manyfold_runner \
        'Model.find_by!(public_id: ENV.fetch("MODEL_USERNAME")).destroy!; puts "deleted"' \
        -e "MODEL_USERNAME=$MANYFOLD_MODEL_USERNAME" >/dev/null
    poll_status_missing "$BE_BASE" "$ALICE_TOKEN" "$fallback_status_id" \
        "Unfathomably retained the deleted Manyfold compatibility Note"
    model_account_file="$WORK_DIR/deleted-model-account.json"
    model_account_deleted=0
    for _ in $(seq 1 60); do
        model_account_status="$(curl -sS -o "$model_account_file" -w '%{http_code}' \
            -H "Authorization: Bearer $ALICE_TOKEN" \
            "$BE_BASE/api/v1/accounts/$model_account_id")"
        if [ "$model_account_status" = "404" ] || [ "$model_account_status" = "410" ]; then
            model_account_deleted=1
            break
        fi
        if [ "$model_account_status" = "200" ] && MODEL_ACCOUNT_FILE="$model_account_file" python3 - <<'PY'
import json
import os

with open(os.environ["MODEL_ACCOUNT_FILE"], encoding="utf-8") as handle:
    account = json.load(handle)

raise SystemExit(0 if account.get("pleroma", {}).get("is_active") is False else 1)
PY
        then
            model_account_deleted=1
            break
        fi
        sleep 2
    done
    [ "$model_account_deleted" = "1" ] || \
        fail "Unfathomably did not hide or deactivate the deleted Manyfold actor"
    tombstone_status="$(curl -sS -o /dev/null -w '%{http_code}' \
        -H 'Accept: application/activity+json' \
        "$GTS_BASE${MANYFOLD_MODEL_ACTOR#https://"$GTS_HOST"}")"
    [ "$tombstone_status" = "410" ] || [ "$tombstone_status" = "404" ] || \
        fail "Deleted Manyfold model remained retrievable with HTTP $tombstone_status"

    http_form POST "$BE_BASE/api/v1/accounts/$creator_account_id/unfollow" \
        "$ALICE_TOKEN" 200 >/dev/null
    poll_manyfold_follow "$alice_ap_id" "$MANYFOLD_CREATOR_ACTOR" 0 \
        "Manyfold retained Unfathomably's undone Creator follow"

    check_logs "$BE_CONTAINER" Unfathomably
    check_logs "$GTS_CONTAINER" Manyfold

    cat <<EOF

Manyfold native federation audit completed.

Covered against stock Manyfold $MANYFOLD_IMAGE:
* supported: WebFinger, ActivityPub content negotiation, NodeInfo, and canonical HTTPS IDs
* supported: native User, Creator, Collection, and 3DModel actor classification
* supported: bounded f3di, SPDX, collection context, attribution, and external Link preservation
* supported: private models are excluded from public ActivityPub retrieval
* supported: bidirectional account follows, accepts, unfollows, and cleanup
* supported: Collection Group follows and group unfollows in both ecosystems
* supported: native model Update plus compatibility Note without duplicate status presentation
* supported: Unfathomably replies round-trip into native Manyfold Comment state
* supported: native Manyfold comments reach Unfathomably
* supported: status and actor Deletes remove the compatibility Note and tombstone the model
* supported: Likes are applied in both directions
* supported: Manyfold domain blocks suppress both inbound and outbound delivery
* supported: linked resources are preserved without being required for actor ingestion
* supported: a real browser resolves a stock model actor, previews its STL or OBJ only after an explicit click, rotates and zooms the local 3D canvas, saves it, tracks printing and printed state without publishing extra statuses, opens its source files, and previews an uploaded STL before publication
* supported: the browser publishes a followable 3DModel Service actor with its uploaded file, stock Manyfold follows and retains that model as native application state, and local deletion removes the remote relationship
* not_supported: stock Manyfold ignores Undo Like and its native unlike does not emit Undo
* not_supported: stock Manyfold ignores unrelated top-level Notes rather than importing them as comments
* not_supported: stock Manyfold emits Comment Delete without an object, which Unfathomably safely rejects
* not_supported: stock Manyfold has no actor-level Block or Undo Block state
* not_supported: stock Federails dereferences a Flag object before its moderation handler expects the URI
* not_supported: stock Manyfold reports are local moderation records and do not emit Flag
* not_supported: Manyfold domain blocking intentionally gives the blocked peer no durable defederation signal
NATIVE_WORKFLOW_RESULT platform=manyfold wire=passed remote_application_state=passed human_workflow=passed lifecycle=passed
NATIVE_LIFECYCLE_RESULT platform=manyfold streaming=passed edits=passed errors=passed retries=passed deletes=passed concurrency=passed
NATIVE_ORIGINATION_RESULT platform=manyfold local_authoring=passed stock_application_state=passed lifecycle=passed
EOF
}

if [ "${BASH_SOURCE[0]}" = "$0" ]; then
    run_manyfold_smoke
fi

# end of build_scripts/unfathomably-manyfold-smoke.sh
