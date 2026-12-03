/*
 * Project: Unfathomably federation qualification
 * File: unfathomably-nodebb-private-hosts.cjs
 * Purpose: Initialize stock NodeBB's exact-host allowlist in private QA workers.
 * Responsibilities: permit only reserved fixture DNS names in the app and its
 * inherited worker threads, whose modules do not run application plugin hooks.
 * This file does not alter requests, DNS, TLS checks, signatures or peer source.
 */

'use strict';

if (process.env.NODEBB_SMOKE_PRIVATE_TLS === '1') {
  if (process.env.NODEBB_PUBLIC_ORIGINS !== '0') {
    throw new Error('Private NodeBB host allowance requires explicit private mode');
  }

  const hosts = String(process.env.NODEBB_SMOKE_ALLOW_HOSTS || '').split(',');
  const label = '[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?';
  const fixtureHost = new RegExp(`^(?:${label}\\.)+test$`);
  if (hosts.length !== 3 || new Set(hosts).size !== 3 ||
      hosts.some(host => host.length > 253 || !fixtureHost.test(host))) {
    throw new Error('Private NodeBB allowance requires three distinct .test hosts');
  }

  // NODE_OPTIONS is inherited by workerpool threads. Each thread owns a separate
  // module cache and Set, so the app's filter:request.init hook alone is not
  // enough. Populate the existing stock Set before sendWorker imports it.
  const { allowList } = require('/usr/src/app/src/ssrf.js');
  hosts.forEach(host => allowList.add(host));
}

/* end of unfathomably-nodebb-private-hosts.cjs */
