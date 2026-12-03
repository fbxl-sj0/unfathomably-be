<!--
Project: Unfathomably interoperability audit
File: UPSTREAM_MATRIX_BLOCK_LIFECYCLE_INTEGRITY_2026-10-06.md
Purpose: Record native block lifecycle repairs found during the Pixelfed comparison.
Responsibilities: Executable evidence, source boundaries and remaining requirements.
Does not claim FEP-070c support, complete release qualification or deployment.
-->

# Block lifecycle integrity

The retained Pixelfed comparison is
[`ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f`](https://github.com/pixelfed/pixelfed/commit/ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f).
Its private block synchronization work requires successful native block mutations
to be distinguishable from failed or partially applied moderation decisions.

## Native repairs

- `User.block/2` applies follow rejection/removal, subscription removal, counter
  updates, conversation read acknowledgement and block storage in one database
  transaction. Returned failures roll back earlier SQL changes.
- Cleanup helpers return explicit errors rather than ignoring them or raising
  from a missing match branch. The existing `unfollow_blocked` policy is retained.
- Both participating account caches are evicted when the block transaction exits,
  including when a nested rollback unwinds the function. Counter helpers must not
  leave values from rolled-back cleanup in those caches.
- The incoming ActivityPub Block side effect propagates persistence failures.
  Disappeared actors return a normal error instead of a successful response.
- Missing cached actors in helper block/unblock lookups and Undo processing
  return the same explicit error contract rather than a function-clause error
  or `nil`.
- Scoped group moderation Blocks remain distinct from global account blocks.
  No private collection endpoint, digest header or new capability is advertised.

## Executable evidence

- Seventeen new regressions and 46 existing ActivityPub side-effect cases pass:
  63 tests in total, against the real isolated PostgreSQL database.
- Restoring the original two runtime files makes 12 of the same 17 regressions
  fail. The five unchanged successful contracts continue to pass.
- Formatting and warnings-as-errors compilation pass.
- Strict Credo runs all 70 configured checks on the three changed source/test
  files. It reports 44 existing `User` module diagnostics. Their filename,
  scope, trigger, category, message and status match the original runtime
  exactly. There are no added diagnostics, but the strict gate still fails.
- The reused QA tree is restored to the exact behavior-tested three-file
  identity and its private PostgreSQL instance is stopped.

Failure injection is at the actual persistence, rejection and read-acknowledgement
boundaries. Tests inspect persisted relationships, counters and cached account
values. The local Block test runs through `CommonAPI` and the actual ActivityPub
pipeline; failed storage must not leave a new Block envelope behind.

These tests do not prove separate-node cache convergence, race-free concurrent
follow creation, remote delivery or the complete federation matrix. No production
interaction, live database change or deployment is part of this checkpoint.

## Remaining requirements

The full private block-sync comparison stays open. Native disclosure provenance,
legacy-block handling, managed and bridged actor roles, verified signer authority,
the authenticated endpoint, destination-scoped digest pairs, complete-snapshot
removal safety, bounded reconciliation, lifecycle cleanup and opt-in capability
selection remain to be finished. A header digest cannot authorize unblocking.

The 44 retained strict diagnostics must be repaired before global qualification.
The remaining commit comparisons, dependency/vendor-security checks, complete
matrix, retained migration/cache gates, B-to-A deployment and all accessible
page ten-minute browser/backend soak also remain required.

Both changelogs record this backend work. No frontend runtime or API change was
needed. Exact source hashes and result references are kept in the guarded
`native-api-ui-115` receipt and `native-115-qualification.json`.

## Resource use

One existing source, dependency and build tree was reused. Only three files were
staged for each control run. No full backups or new build trees were created.
Only owned, obsolete native115 staging is eligible for cleanup after proof and
QA restoration; user media and backups are not touched.

<!-- end of UPSTREAM_MATRIX_BLOCK_LIFECYCLE_INTEGRITY_2026-10-06.md -->
