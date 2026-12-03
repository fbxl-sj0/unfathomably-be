/*
 * Project: Unfathomably federation qualification
 * File: qualification-peertube-response-capture.test.cjs
 * Purpose: Keep real browser mutation evidence available across navigation.
 * Responsibilities: Test the actual capture helper, failures and cleanup.
 * This file intentionally does NOT launch browsers or fabricate backend state.
 */

'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, 'unfathomably-peertube-workflow-browser.cjs'), 'utf8');
const definition = source.match(/^async function captureMutationResponse\([^]*?^\}/m);
assert.ok(definition, 'The real browser response helper must exist');
const capture = vm.runInNewContext(`${definition[0]}\ncaptureMutationResponse;`, {
  Buffer, URL, clearTimeout, setTimeout,
});

function fixture(options = {}) {
  let handler;
  let available = true;
  const state = { fetches: 0, fulfilled: 0, aborted: 0, fallbacks: 0, unrouted: 0 };
  const body = options.body || Buffer.from(JSON.stringify(options.payload || { id: 'video-1' }));
  const response = {
    body: async () => {
      if (!available) throw new Error('Browser resource was released');
      if (options.bodyError) throw options.bodyError;
      return body;
    },
    status: () => options.status || 200,
    url: () => 'https://qa.example/api/v1/discovery/native-objects/video-1',
  };
  const route = {
    abort: async () => { state.aborted += 1; },
    fallback: async () => { state.fallbacks += 1; },
    fetch: async () => {
      state.fetches += 1;
      if (options.fetchError) throw options.fetchError;
      return response;
    },
    fulfill: async (value) => {
      assert.equal(value.response, response);
      assert.equal(value.body, undefined, 'Do not replace the backend body');
      assert.equal(value.status, undefined, 'Do not replace the backend status');
      state.fulfilled += 1;
      available = false;
    },
    request: () => ({ method: () => 'PUT' }),
  };
  const page = {
    route: async (matcher, callback) => {
      assert.equal(matcher(new URL(response.url())), true);
      assert.equal(matcher(new URL('https://qa.example/other')), false);
      handler = callback;
    },
    unroute: async (_matcher, callback) => {
      assert.equal(callback, handler);
      state.unrouted += 1;
    },
  };
  return { page, response, route, state, trigger: () => handler(route),
    otherMethod: () => handler({ ...route, request: () => ({ method: () => 'GET' }) }) };
}

const endpoint = '/api/v1/discovery/native-objects/video-1';

test('retains real JSON after the browser resource is released', async () => {
  const f = fixture();
  const result = await capture(f.page, 'PUT', endpoint, f.trigger);
  await assert.rejects(f.response.body(), /resource was released/);
  assert.equal(result.status(), 200);
  assert.equal(result.ok(), true);
  assert.equal(JSON.parse(await result.text()).id, 'video-1');
  assert.equal(f.state.fetches, 1);
  assert.equal(f.state.fulfilled, 1);
  assert.equal(f.state.unrouted, 1);
});

test('preserves conflict details and status', async () => {
  const payload = { error: 'changed in another window', current_updated_at: 'revision-2' };
  const f = fixture({ status: 409, payload });
  const result = await capture(f.page, 'PUT', endpoint, f.trigger);
  assert.equal(result.status(), 409);
  assert.equal(result.ok(), false);
  assert.deepEqual(JSON.parse(await result.text()), payload);
});

test('does not turn server errors into successful replies', async () => {
  const f = fixture({ status: 503, payload: { error: 'unavailable' } });
  const result = await capture(f.page, 'PUT', endpoint, f.trigger);
  assert.equal(result.status(), 503);
  assert.equal(result.ok(), false);
  assert.equal(JSON.parse(await result.text()).error, 'unavailable');
});

for (const option of ['fetchError', 'bodyError']) {
  test(`propagates ${option} and removes the route`, async () => {
    const f = fixture({ [option]: new Error('transport unavailable') });
    await assert.rejects(capture(f.page, 'PUT', endpoint, f.trigger), /transport unavailable/);
    assert.equal(f.state.aborted, 1);
    assert.equal(f.state.fulfilled, 0);
    assert.equal(f.state.unrouted, 1);
  });
}

test('cleans up when the visible action fails', async () => {
  const f = fixture();
  await assert.rejects(capture(f.page, 'PUT', endpoint, async () => {
    throw new Error('button unavailable');
  }), /button unavailable/);
  assert.equal(f.state.fetches, 0);
  assert.equal(f.state.unrouted, 1);
});

test('falls back for unrelated methods without sending another mutation', async () => {
  const f = fixture();
  await capture(f.page, 'PUT', endpoint, async () => {
    await f.otherMethod();
    await f.trigger();
  });
  assert.equal(f.state.fallbacks, 1);
  assert.equal(f.state.fetches, 1);
});

test('bounds a missing response and removes the route', async () => {
  const f = fixture();
  await assert.rejects(capture(f.page, 'PUT', endpoint, async () => {}, 10), /Timed out capturing/);
  assert.equal(f.state.unrouted, 1);
});

test('rejects oversized metadata without fulfilling a truncated body', async () => {
  const f = fixture({ body: Buffer.alloc(4 * 1024 * 1024 + 1) });
  await assert.rejects(capture(f.page, 'PUT', endpoint, f.trigger), /exceeds four MiB/);
  assert.equal(f.state.fulfilled, 0);
  assert.equal(f.state.aborted, 1);
  assert.equal(f.state.unrouted, 1);
});

/* end of qualification-peertube-response-capture.test.cjs */
