/*
 * Project: Unfathomably qualification tooling
 * File: qualification-browser-evidence.cjs
 * Purpose: validate measured browser and backend coverage against owned expectations.
 * Responsibilities: exact registrations, actual dwell and clean observation windows.
 * This file does not launch browsers, infer expectations from reports or deploy.
 */
'use strict';

const MAX_ITEMS = 10000;
const MAX_NAME = 4096;
const MAX_OBSERVATION = 12 * 60 * 60 * 1000;

function registrations(values, label) {
  if (!Array.isArray(values) || values.length === 0 || values.length > MAX_ITEMS ||
      values.some(value => typeof value !== 'string' || !value.length || value.length > MAX_NAME) ||
      new Set(values).size !== values.length) {
    throw new Error('Invalid or duplicate browser ' + label);
  }
  return values;
}

function matchRegistrations(actual, required, exact, label) {
  registrations(actual, label);
  registrations(required, 'required ' + label);
  const present = new Set(actual);
  if (required.some(value => !present.has(value)) ||
      (exact && actual.some(value => !required.includes(value)))) {
    throw new Error('Incomplete or unregistered browser ' + label);
  }
}

function emptySignals(values, label) {
  if (!Array.isArray(values) || values.length !== 0) {
    throw new Error('Missing or dirty browser ' + label);
  }
}

function validateBrowserEvidence(check, report) {
  const duration = check.observationMs === undefined ? 600000 : check.observationMs;
  if (!Number.isSafeInteger(duration) || duration < 1 || duration > MAX_OBSERVATION ||
      typeof check.authenticated !== 'boolean') {
    throw new Error('Invalid browser observation contract');
  }
  registrations(check.routes, 'required routes');
  registrations(check.nodes, 'required nodes');
  if (!report || report.authenticated !== check.authenticated ||
      !Number.isSafeInteger(report.observationMs) || report.observationMs < duration) {
    throw new Error('Browser authentication or observation differs from the contract');
  }
  emptySignals(report.failures, 'failures');
  emptySignals(report.signals, 'signals');
  const pages = report.pages;
  if (!Array.isArray(pages) || pages.length > MAX_ITEMS) throw new Error('Missing browser pages');
  matchRegistrations(pages.map(page => page?.requestedPath), check.routes, check.exactCases, 'routes');

  const windows = pages.map(page => {
    const start = Date.parse(page.startedAt);
    const end = Date.parse(page.finishedAt);
    /*
     * Loading time is not soak time. A page that spent ten minutes fetching and
     * zero minutes observing must not pass a ten-minute browser qualification.
     * The frontend records observedMs with its monotonic clock after readiness.
     */
    if (page.failed !== false || !Number.isFinite(start) || !Number.isFinite(end) ||
        end - start < duration || !Number.isSafeInteger(page.observedMs) ||
        page.observedMs < duration || page.observedMs > MAX_OBSERVATION) {
      throw new Error('Incomplete measured browser route observation');
    }
    emptySignals(page.events, 'page events');
    return { start, end };
  });

  const backend = report.backend;
  if (!backend || backend.checked !== true) throw new Error('Missing backend observation');
  emptySignals(backend.errors, 'backend errors');
  emptySignals(backend.warnings, 'backend warnings');
  matchRegistrations(backend.nodes, check.nodes, check.exactCases, 'backend nodes');
  const backendStart = Date.parse(backend.startedAt);
  const backendEnd = Date.parse(backend.finishedAt);
  if (!Number.isFinite(backendStart) || !Number.isFinite(backendEnd) ||
      windows.some(window => backendStart > window.start || backendEnd < window.end)) {
    throw new Error('Backend observation does not cover the browser window');
  }
}

module.exports = { validateBrowserEvidence };
/* end of qualification-browser-evidence.cjs */
