<!--
Project: Unfathomably upstream matrix
File: UPSTREAM_MATRIX_LOCAL_GROUP_ADMISSION_2026-10-06.md
Purpose: Record native group-admission implementation and scoped evidence.
Responsibilities: Distinguish peer inspiration, actual repairs and remaining gates.
This document does not certify the entire release or live deployment.
-->

# Local group admission and post-commit setup

Checkpoint: native-api-ui-109. Overall goal remains active.

## Peer comparison

WriteFreely `500a04e1100c3bd456f6f3b12cc90cca36436c76` adds a collection
creation count and admission check in its datastore. Its complete primary patch
was read at checkpoint108 and reused here; this is not another newly read patch.

The native equivalent is local Group actor creation. The existing constructor
inserted the actor, cached it, attempted ownership and follow setup without
checking those results, and attempted protocol metadata synchronously. It had
no per-owner admission transaction.

## Native repair

- Added `:instance, :max_owned_groups`, default 100, with an AdminFE-visible
  description. The count covers active owned local Group actors. Zero disables
  new creation, not management of existing groups; invalid configuration fails
  closed.
- Lock the persisted active local owner with `FOR UPDATE` before capacity
  checking and RSA key allocation. A competing connection rechecks the count
  after the first transaction completes.
- Commit actor, active owner membership, accepted follow, accurate initial
  counters and Oban setup job in one repository transaction. Ordinary ownership,
  follow or enqueue failures roll back that state.
- Refuse a separate Oban repository for the setup handoff. Return explicit 422
  capacity and 503 configuration responses, preserving existing nickname errors.
- Refresh caches/counters and attempt initial metadata in a bounded post-commit
  worker. It reloads current authorization, cancels obsolete work, and does not
  recreate an intentionally removed follow. Worker retry settings remain
  operator-configurable through the existing WorkerHelper contract.

The real-connections test observes `pg_blocking_pids`. Only one connection may
allocate the final group; the second must return a capacity error before key
allocation. This is not just a mocked check of a counter.

## Scoped qualification

The successful run is `native-109-green-fixed2`:

| Evidence | Result |
| --- | --- |
| New admission, API, worker and race regressions | 32 passed |
| Existing group controller/membership regressions | 4 passed |
| Total focused cases | 36 passed |
| Strict Credo | 70 checks on 10 source/config/test files, no issues |
| Formatting and check-formatted |Passed |
| Warnings-as-errors compilation |Passed |
| Final constructor/controller counterfactual | 14/32 passed, 18 behavioral failures |
| Post-counterfactual QA restoration |Exact successful 10-file identity, compile passed |
| Private PostgreSQL |Stopped |

The final counterfactual holds new helpers, tests and configuration constant,
restoring only the original constructor/controller. Runtime quota values are
supplied by the tests. It demonstrates missing admission/transaction boundaries,
ignored setup errors, stale returned counters and a missing-creator foreign-key
exception, rather than relying on harness compile failures.

Earlier harness corrections are preserved in the state artifacts: PowerShell
replacement-string quoting, an imported `create/2` name collision, Oban worker
normalization, strict helper structure and committed-fixture actor identity.
The new committed fixture now has a unique actor URI and both synchronous and
ExUnit cleanup. One earlier private fixture was removed from reused QA.

The initial new worker's redundant fallback was rejected by warnings-as-errors
and removed before successful qualification. It is not counted as another
upstream finding.

## Limits and remaining work

`Nostr.Community.publish_metadata/1` currently returns `:ok` even when its
underlying publication operations fail. The worker's mocked error case proves
error propagation at its boundary, not durable Nostr relay/admin publication.
That real publisher receipt/return contract still needs repair and qualification.
No protocol wire delivery is claimed by this batch.

Full consolidated BE/FE tests, strict checks, dependency/vendor security review,
the complete peer matrix, immutable FE build, B-to-A deployment, migration/cache
gates, historical quote-counter consistency repair and every accessible page's
ten-minute browser/backend soak remain required. The separate last-slot hashtag
follow race proof also remains pending.

Both canonical changelogs are updated. There is no FE runtime change in this
batch. Live social-a/social-b remain on the previously qualified deployment,
not these staged sources.

## Resource use

Existing QA database, dependencies and build tree were reused. The four
source-only preimages total 384,854 bytes. No full source/database/media backup
and no extra build tree were created. No production posts, follows, reactions,
messages, accounts or tokens were created.

<!-- end of UPSTREAM_MATRIX_LOCAL_GROUP_ADMISSION_2026-10-06.md -->
