<!--
Project: Unfathomably upstream interoperability audit
File: UPSTREAM_MATRIX_FOLLOWER_SNAPSHOT_INTEGRITY_2026-10-06.md
Purpose: Record the native transfer of conservative remote-state repair.
Responsibilities: Source repairs, actual SQL proof and explicit remaining scope.
Does not claim private block-list synchronization or a completed release.
-->

# Follower snapshot integrity

The Pixelfed block-sync comparison remains associated with
`ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f`. Its captured service does not
declare the inbound method invoked by that patch. This is not copied as a
working feature or used to advertise FEP-070c support.

We also recovered the original FEP-070c revision and the current draft.
The newer text makes destructive reconciliation contingent on a complete,
consistent collection and recommends protecting recently recorded state.
This exposed related native races in our existing FEP-8fcf follower worker.

## Native repairs

- Pending acceptance is an atomic SQL update restricted to the selected row ID,
  follower, following account and still-pending state. Cancellation, rejection
  or replacement cannot be resurrected by a delayed snapshot.
- Removal is an atomic SQL delete restricted to the selected row ID, account
  pair, still-accepted state and last-change cutoff. A concurrent state update
  is rechecked after waiting on the database row lock.
- Recently changed accepted follows receive a ten-minute grace window.
  Old stale relationships still disappear and counters are refreshed.
- Skipped recent removals keep the existing job scheduled for another signed
  fetch. Quiet peers need not send another activity before repair can finish.
- The same actor/URL/digest job stays unique for its entire incomplete lifetime,
  including while snoozed. The former five-minute uniqueness period was shorter
  than the removal grace window.
- Conditional no-ops do not update counters or emit relationship state changes.
  Mutation failures are returned instead of being silently ignored.
- Fetch response classification was split from request construction without
  changing response status handling, signing, timeout, body limit or public-only
  routing.

## Scoped evidence

- 16 new regressions plus 29 existing authenticated-header tests: 45 passed.
- Strict Credo: 70 checks on three changed source/test files, zero issues.
- Formatting and warnings-as-errors compilation passed.
- Original two runtime owners fail 10 of the same 16 regressions.
- Both real separate-connection row-lock races pass the repaired code and fail
  the original code. The tests observe the worker waiting on a database lock;
  they do not replace conditional mutation SQL with a mock.
- A scheduled job backdated beyond the former uniqueness window is still
  coalesced with the new job.
- Exact five-file qualified QA identity restored; private PostgreSQL stopped.
- One shared source/dependency/build environment reused. No full backups,
  production interactions or new build trees were created.

HTTP transport is isolated, while signing, reconciliation, counters and SQL
run against private PostgreSQL. These tests do not prove actual remote network
delivery, cross-node cache behavior or the complete compatibility matrix.

## Remaining comparison

Private block synchronization is not implemented or advertised by this work.
The retained peer owner still needs native assessment of disclosure eligibility
and policy, application/bridged actor roles, verified signer authority,
destination-scoped pairs, an authenticated private endpoint, consistent digest
and collection snapshots, bounded reconciliation, lifecycle cleanup and opt-in
capability advertisement. A digest hint alone must never authorize destructive
block repair or reveal an undisclosed block.

Consolidated dependency/vendor security, complete matrix, HA deployment and
browser/backend qualification also remain open. No production deployment is
claimed by this checkpoint. Both changelogs are updated; no frontend runtime
or API change was needed.

Primary specification:
[FEP-070c](https://codeberg.org/fediverse/fep/src/branch/main/fep/070c/fep-070c.md).
Exact recovered revisions and source hashes are in
`native-114-qualification.json`, together with the guarded canonical receipt.

<!-- end of UPSTREAM_MATRIX_FOLLOWER_SNAPSHOT_INTEGRITY_2026-10-06.md -->
