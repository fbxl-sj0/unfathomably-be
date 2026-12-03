# September 22 streaming follow-up

## Findings and source changes

- Confirmed that local group repeats can run inside a Create transaction.
  Announce side effects previously broadcast before that outer commit, making
  a post temporarily invisible to a socket on the other application node.
  Transactional Announce delivery now uses a bounded Oban job, committed with
  the activity and reloaded before normal visibility-filtered streaming.
- Native Nostr lookups consumed unrelated mailbox messages, including replies
  to an outer lookup when ingestion recursively resolved another reference.
  Selective receive now matches the owned relay/subscription pair only.
- Relay disconnect, timeout, and rejection had been treated like completed
  empty results. They now remain explicit lookup failures with the existing
  bounded incoming-worker retries. No jobs were manually discarded.
- Simplified the nested stream-delivery guards introduced by the preceding
  patch and removed duplicated socket registration implementations.

The earlier two native-not-found jobs were no longer present when inspected.
Their final outcome cannot be established from the retained rows. A newer
90-second receiver timeout had already completed on its second attempt.

## Qualification and rollout

Focused qualification passed 209 tests with one excluded test. This includes
the earlier five-suite gate plus pipeline, side effects, native lookup, and
transactional delivery regressions. Three existing stream tests now execute
the queued delivery before asserting the hydrated boost and filtering rules.
Formatting passed. Strict Credo over the eight changed Elixir files still
reports 37 refactoring and 41 design suggestions in existing modules/tests;
the new worker and two new regression files have no reported findings.
No checks were disabled. The broader style backlog is not claimed resolved.

Rollout is staged social-b first, then social-a. The new Oban worker requires
pausing only social-a's background queue during the mixed-version interval;
otherwise old code could claim a job whose module it cannot load. Existing
incoming/publisher queues remain active, and the restart restores the normal
background queue. No frontend source changes or database migrations are needed.

Qualification evidence is retained under
`/var/tmp/unf-audit-20260922-stream-followup/` on social-a.

## Deployed state

- Social-b restarted at 22:05:40 UTC; social-a at 22:08:03 UTC. Production
  compilation with warnings treated as errors passed on each host. Both are
  ready, have two connected application nodes, and use their existing local
  replicated media directories. Background queues are unpaused.
- The ten scoped source/test/document paths hash-match the canonical BE.
  No migrations were required. Scoped source/BEAM rollback archives are named
  `source-before-stream-followup-20260922T2200Z.tgz` on each application node.
- The new worker had completed three real jobs with no failures at 22:09 UTC.
  PostgreSQL replication lag was zero and no sessions were blocked.
- Authenticated home API reads succeeded on A, B, and public Caddy. All three
  authenticated user WebSockets held for 65 seconds and received two pings
  each, with no unexpected close. No user-feed update arrived in this quiet
  window, so this observation does not prove live event fanout by itself.
  Transactional delivery and filtering are covered by the focused tests.
- The unchanged FE entry `index-Pp58qt3_` and service-worker SHA-256
  `68d16d3dfeaee74ff5a32873d5baa0cb778e04f8e849c4ed87d63d51e7e12b97`
  match on both nodes and Caddy. No production content was created for tests.

## Remaining observations

The operational RPC helper used a visible temporary Erlang node, producing
peer-disconnected diagnostics when it exited. A hidden administrative node
would avoid polluting the application peer list; approval to correct that
helper was requested. Direct LAN API probes also produced forwarded-IP
warnings; the public Caddy probe did not. These are attributed test effects,
not evidence that public reverse-proxy headers are missing.

There were startup database-client disconnect notices on both nodes, without
subsequent service restarts or blocked database sessions. A remote featured
collection reset its HTTP/2 stream, and a remote media host returned HTTP 405.
Those outcomes remain recorded rather than relabelled as successful delivery.
They do not establish a further local source defect from this observation.

<!-- end of log-audit-20260922-stream-followup.md -->
