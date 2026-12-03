/*
 * Project: Unfathomably qualification tooling
 * File: qualification-browser-evidence.test.cjs
 * Purpose: prove malformed and merely configured browser coverage cannot pass.
 * Responsibilities: independent route/node expectations and runner integration.
 * This file does not contact a server or modify production accounts or content.
 */
'use strict';

const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
const { validateBrowserEvidence } = require('./qualification-browser-evidence.cjs');
const { checkEvidence } = require('./qualification-runner.cjs');

function fixture() {
  const startedAt = '2026-10-08T00:00:00.000Z';
  const finishedAt = '2026-10-08T00:10:01.000Z';
  return {
    check: { type: 'browser', authenticated: true, observationMs: 600000,
      routes: ['/', '/notifications'], nodes: ['social-a', 'social-b'], exactCases: true },
    report: { authenticated: true, observationMs: 600000, failures: [], signals: [],
      pages: ['/', '/notifications'].map(requestedPath => ({
        requestedPath, startedAt, finishedAt, observedMs: 600000, failed: false, events: [],
      })),
      backend: { checked: true, nodes: ['social-a', 'social-b'], errors: [], warnings: [],
        startedAt: '2026-10-07T23:59:59.000Z', finishedAt: '2026-10-08T00:10:02.000Z' },
    },
  };
}

function refuses(mutate, pattern = /browser|Browser|Backend|backend/) {
  const value = fixture();
  mutate(value);
  assert.throws(() => validateBrowserEvidence(value.check, value.report), pattern);
}

test('browser_accepts_complete_measured_clean_coverage', () => {
  const { check, report } = fixture();
  assert.doesNotThrow(() => validateBrowserEvidence(check, report));
});
test('browser_rejects_loading_time_as_observed_dwell', () => {
  refuses(({ report }) => { report.pages[0].observedMs = 0; });
});
test('browser_rejects_missing_measured_dwell', () => {
  refuses(({ report }) => { delete report.pages[0].observedMs; });
});
test('browser_rejects_short_measured_dwell', () => {
  refuses(({ report }) => { report.pages[0].observedMs = 599999; });
});
test('browser_rejects_duplicate_route_records', () => {
  refuses(({ report }) => { report.pages.push({ ...report.pages[0] }); });
});
test('browser_rejects_missing_required_route', () => {
  refuses(({ report }) => { report.pages.pop(); });
});
test('browser_rejects_unregistered_exact_route', () => {
  refuses(({ report }) => { report.pages.push({ ...report.pages[0], requestedPath: '/settings' }); });
});
test('browser_rejects_wrong_authentication', () => {
  refuses(({ report }) => { report.authenticated = false; });
});
test('browser_rejects_page_warning_hidden_by_summary', () => {
  refuses(({ report }) => { report.pages[0].events.push({ kind: 'console-warning', text: 'warning' }); });
});
test('browser_rejects_missing_summary_signals', () => {
  refuses(({ report }) => { delete report.signals; });
});
test('browser_rejects_missing_backend_node', () => {
  refuses(({ report }) => { report.backend.nodes.pop(); });
});
test('browser_rejects_duplicate_backend_node', () => {
  refuses(({ report }) => { report.backend.nodes.push('social-a'); });
});
test('browser_rejects_partial_backend_window', () => {
  refuses(({ report }) => { report.backend.startedAt = '2026-10-08T00:00:01.000Z'; });
});
test('browser_rejects_invalid_page_window', () => {
  refuses(({ report }) => { report.pages[0].finishedAt = '2026-10-07T23:59:59.000Z'; });
});
test('browser_rejects_empty_expected_routes', () => {
  refuses(({ check }) => { check.routes = []; });
});
test('browser_rejects_missing_expected_nodes', () => {
  refuses(({ check }) => { delete check.nodes; });
});
test('browser_rejects_nonpositive_contract_duration', () => {
  refuses(({ check }) => { check.observationMs = 0; });
});
test('browser_rejects_failed_page', () => {
  refuses(({ report }) => { report.pages[0].failed = true; });
});
test('browser_rejects_backend_warning', () => {
  refuses(({ report }) => { report.backend.warnings.push('database warning'); });
});
test('browser_rejects_fractional_measured_dwell', () => {
  refuses(({ report }) => { report.pages[0].observedMs = 600000.5; });
});
test('browser_runner_enforces_measured_dwell', () => {
  const { check, report } = fixture();
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'uf-browser-evidence-'));
  const file = path.join(root, 'browser.json');
  try {
    check.artifact = 'browser.json';
    report.pages[0].observedMs = 0;
    fs.writeFileSync(file, JSON.stringify(report));
    assert.throws(() => checkEvidence(check, root, { code: 0 }, {}), /measured browser/);
  } finally {
    // Only one explicitly owned file and its now-empty directory are removed.
    assert.equal(fs.realpathSync(root), path.resolve(root));
    fs.unlinkSync(file);
    fs.rmdirSync(root);
  }
});
/* end of qualification-browser-evidence.test.cjs */
