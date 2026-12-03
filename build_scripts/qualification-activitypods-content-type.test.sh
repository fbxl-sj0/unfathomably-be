#!/usr/bin/env bash

# Project: Unfathomably federation qualification
# File: qualification-activitypods-content-type.test.sh
# Purpose: Keep ActivityPods C2S requests on the stock JSON parser.
# Responsibilities: Test the actual harness helper and unmodified peer parser.
# This file does not start peer services, fetch images, or send network traffic.

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
IMAGE="${ACTIVITYPODS_IMAGE:-unfathomably-activitypods-stock:8e0efd6e4df5}"

docker image inspect "$IMAGE" >/dev/null
docker run --rm -i --network none \
    --mount "type=bind,src=$SCRIPT_DIR/unfathomably-activitypods-smoke.sh,dst=/qualification/harness.sh,readonly" \
    --entrypoint node "$IMAGE" <<'JS'
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const { execFileSync } = require('node:child_process');
const { createRequire } = require('node:module');
const { Readable } = require('node:stream');

const stockRequire = createRequire('/app/backend/package.json');
const middleware = stockRequire('@semapps/middlewares');
const source = fs.readFileSync('/qualification/harness.sh', 'utf8');
const helper = source.match(/^activitypods_outbox_activity\(\) \{\n[\s\S]*?^\}/m);
assert.ok(helper, 'The actual outbox helper must remain available');

const payload = JSON.stringify({
  '@context': 'https://www.w3.org/ns/activitystreams',
  type: 'Follow',
  actor: 'https://pod.example/alice',
  object: 'https://peer.example/users/bob',
});

const script = [
  'set -euo pipefail',
  'GTS_BASE=https://pod.example',
  'GTS_USERNAME=alice',
  'ACTIVITYPODS_TOKEN=fixture-token',
  'activitypods_post_location() { printf "%s\\0" "$@"; }',
  helper[0],
  'activitypods_outbox_activity "$PAYLOAD"',
].join('\n');
const args = execFileSync('bash', ['-c', script], {
  env: { ...process.env, PAYLOAD: payload },
}).toString().split('\0').slice(0, -1);

assert.deepEqual(args, [
  'https://pod.example/alice/outbox', 'fixture-token', payload,
  '201', 'application/activity+json',
]);

const invoke = (fn, req) => new Promise((resolve, reject) => {
  Promise.resolve(fn(req, {}, error => error ? reject(error) : resolve()))
    .catch(reject);
});

async function parse(contentType) {
  const req = Readable.from([payload]);
  req.headers = { 'content-type': contentType, accept: 'application/ld+json' };
  req.method = 'POST';
  req.$ctx = { meta: {} };
  req.$params = { username: 'alice' };
  for (const fn of [middleware.parseHeader, middleware.negotiateContentType,
    middleware.parseJson, middleware.parseFile]) {
    await invoke(fn, req);
  }
  return req;
}

(async () => {
  // Preserve the old failure boundary without invoking recursive cloning.
  const old = await parse('application/ld+json; profile="https://www.w3.org/ns/activitystreams"');
  assert.equal(old.$ctx.meta.parser, 'file');
  assert.equal(old.$params.files[0].readableStream, old);

  for (const type of [args[4], 'application/ld+json', 'application/json']) {
    const req = await parse(type);
    assert.equal(req.$ctx.meta.parser, 'json');
    assert.equal(req.$params.files, undefined);
    assert.equal(req.$params.type, 'Follow');
    assert.equal(req.$params.actor, 'https://pod.example/alice');
    assert.equal(req.$params.object, 'https://peer.example/users/bob');
  }
  console.log('ACTIVITYPODS_CONTENT_TYPE_GUARD=passed cases=5 stock_parser=unmodified network=none');
})().catch(error => {
  console.error(error);
  process.exitCode = 1;
});
JS

# end of qualification-activitypods-content-type.test.sh
