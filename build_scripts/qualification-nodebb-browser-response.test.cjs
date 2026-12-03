/*
 * Project: Unfathomably federation smoke tests
 * File: qualification-nodebb-browser-response.test.cjs
 * Purpose: Verify request/stream/UI binding without DevTools body retention.
 * Responsibilities: Exercise the real driver, reject foreign or stale frames.
 * Does not substitute synthetic results for native browser qualification.
 */

'use strict';

const assert = require('node:assert/strict');
const { EventEmitter } = require('node:events');
const fs = require('node:fs');
const path = require('node:path');
const test = require('node:test');
const vm = require('node:vm');

const source = fs.readFileSync(path.join(__dirname, 'unfathomably-nodebb-workflow-browser.cjs'), 'utf8');

function fixture(action, options = {}) {
  const socket = new EventEmitter();
  const page = new EventEmitter();
  let onResponse;
  let bodyReads = 0;
  let streamed = false;
  let contentChecked = false;
  const status = { id: 'status1', uri: 'https://local.example/objects/1', content: 'hello',
    account: { id: 'alice' }, group: { id: 'group1' },
    in_reply_to_id: action === 'reply' ? 'parent1' : null };
  const response = {
    ok: () => (options.httpStatus || 200) === 200,
    status: () => options.httpStatus || 200,
    url: () => 'https://local.example/api/v1/statuses',
    request: () => ({ method: () => 'POST', headers: () => ({ 'content-type': 'application/json' }),
      postData: () => JSON.stringify({ status: options.submittedText || 'hello',
        group_id: options.submittedGroup || 'group1', in_reply_to_id: 'parent1' }) }),
    json: async () => { bodyReads += 1; throw new Error('DevTools body no longer exists'); },
  };
  const control = {};
  control.last = () => control;
  control.first = () => control;
  control.filter = () => control;
  control.getByRole = () => control;
  control.waitFor = async () => {};
  control.fill = async () => {};
  control.click = async () => {
    if (!onResponse) return;
    onResponse(response);
    socket.emit('framereceived', { payload: JSON.stringify({
      event: 'update', payload: JSON.stringify(status),
    }) });
  };
  page.goto = async () => { page.emit('websocket', socket); };
  page.getByRole = () => control;
  page.getByText = value => {
    assert.equal(value, 'hello');
    contentChecked = true;
    return control;
  };
  page.waitForResponse = predicate => new Promise(resolve => {
    onResponse = value => { assert.equal(predicate(value), true); resolve(value); };
  });
  const audit = {
    requireVisibleControl: async () => {},
    requireNaturalInstrument: async () => {},
    requireAuthenticatedStreamReady: async () => {},
    streamCheckpoint: () => 1,
    requireStreamUpdate: async () => { streamed = true; },
    directPass: async () => {},
    finish: () => {},
  };
  const env = { NATIVE_WORKFLOW_SITE: 'https://local.example', NODEBB_WORKFLOW_ACTION: action,
    NODEBB_WORKFLOW_GROUP_ID: 'group1', NODEBB_WORKFLOW_TEXT: 'hello',
    NODEBB_WORKFLOW_PARENT_ID: 'parent1', NODEBB_WORKFLOW_PARENT_ACCOUNT: 'remote@example.com',
    NATIVE_WORKFLOW_CONTRACT: 'contract' };
  const sandbox = { URL, URLSearchParams, Buffer, setTimeout, clearTimeout,
    process: { env }, require: name => {
      if (name === 'playwright') return { chromium: {} };
      if (name === 'contract') return {};
      throw new Error('Unexpected dependency: ' + name);
    } };
  const entry = source.indexOf('\nmain().catch');
  assert.notEqual(entry, -1);
  vm.runInNewContext(source.slice(0, entry) +
    '\nglobalThis.runCompose = compose; globalThis.makeObserver = createNativeStatusObserver;', sandbox);
  const observer = sandbox.makeObserver(page, 'alice', 100);
  return {
    run: async () => {
      try { return await sandbox.runCompose(page, audit, observer); }
      finally { observer.dispose(); }
    },
    observe: timeout => {
      observer.dispose();
      const probe = sandbox.makeObserver(page, 'alice', timeout);
      page.emit('websocket', socket);
      return probe;
    },
    emit: (value, event = 'update') => socket.emit('framereceived', {
      payload: JSON.stringify({ event, payload: JSON.stringify(value) }),
    }),
    status, socket, page,
    checks: () => ({ bodyReads, streamed, contentChecked }),
  };
}

for (const action of ['publish', 'reply']) {
  test(action + ' binds its request, authenticated stream and visible content without reading an evicted body', async () => {
    const current = fixture(action);
    assert.equal((await current.run()).id, 'status1');
    assert.deepEqual(current.checks(), { bodyReads: 0, streamed: true, contentChecked: true });
    assert.equal(current.page.listenerCount('websocket'), 0);
    assert.equal(current.socket.listenerCount('framereceived'), 0);
  });
}

test('HTTP errors still fail the workflow', async () => {
  const current = fixture('publish', { httpStatus: 400 });
  await assert.rejects(current.run(), /Composer returned HTTP 400/);
  assert.equal(current.checks().streamed, false);
});

test('a request with the wrong submitted category fails', async () => {
  await assert.rejects(fixture('publish', { submittedGroup: 'other' }).run(), /did not address/);
});

test('a request with the wrong submitted content fails', async () => {
  await assert.rejects(fixture('publish', { submittedText: 'other' }).run(), /did not submit/);
});

test('foreign authors, groups, parents and old edit events cannot satisfy the new-post observation', async () => {
  const current = fixture('publish');
  const observer = current.observe(100);
  const pending = observer.wait({ groupId: 'group1', parentId: null, text: 'hello' });
  let resolved = false;
  pending.then(() => { resolved = true; });
  current.emit({ ...current.status, account: { id: 'other' } });
  current.emit({ ...current.status, group: { id: 'other' } });
  current.emit({ ...current.status, in_reply_to_id: 'other' });
  current.emit({ ...current.status, content: 'other' });
  current.emit(current.status, 'status.update');
  current.socket.emit('framereceived', { payload: 'not JSON' });
  await Promise.resolve();
  assert.equal(resolved, false);
  current.emit(current.status);
  assert.equal((await pending).id, 'status1');
  observer.dispose();
});

test('missing matching stream data fails rather than falling back to an API read', async () => {
  const current = fixture('reply');
  const observer = current.observe(5);
  await assert.rejects(observer.wait({ groupId: 'group1', parentId: 'parent1', text: 'hello' }),
    /did not arrive/);
  observer.dispose();
});

test('an overlapping stream observation is rejected', () => {
  const current = fixture('publish');
  const observer = current.observe(100);
  observer.wait({ groupId: 'group1', parentId: null, text: 'hello' });
  assert.throws(() => observer.wait({ groupId: 'group1', parentId: null, text: 'hello' }), /already active/);
  observer.dispose();
});

/* end of qualification-nodebb-browser-response.test.cjs */
