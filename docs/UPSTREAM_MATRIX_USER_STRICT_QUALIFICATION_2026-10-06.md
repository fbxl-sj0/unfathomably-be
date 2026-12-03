<!--
Project: Unfathomably interoperability audit
File: UPSTREAM_MATRIX_USER_STRICT_QUALIFICATION_2026-10-06.md
Purpose: Close the account-module strict gate retained by native115.
Responsibilities: Refactor boundaries, executable evidence and remaining scope.
Does not certify the complete release, remaining matrix or live deployment.
-->

# Account-module strict qualification

Native115 recorded 44 original `User` module Credo diagnostics. They are now
resolved without suppressing checks or changing the intended account and
ActivityPub contracts.

## Source changes

- Split relationship-cache eviction, actor cache loading, remote nickname
  lookup and service-actor creation/repair into focused helpers. Existing
  cache fallback diagnostics and returned values remain visible.
- Isolate profile-field verification preservation and pinned-object validation
  from nested callbacks. Pinning still locks the current account row and rolls
  back failed persistence before updating the account cache.
- Keep bulk approve, confirm and suggestion APIs' existing per-user success and
  error result shapes; this refactor does not invent new bulk rollback policy.
- Use explicit email/federation aliases and raw-value query pipelines. Nine
  `from` queries now call `Repo.all` directly with the same query expressions.
  Selection, joins, predicates, ordering and bindings are unchanged in intent.
- Keep fallback clauses grouped with their public functions. Two placement
  mistakes were caught by warnings-as-errors and corrected before qualification.

## Evidence

- Full existing `User` suite: 215 tests passed.
- Native block lifecycle and existing ActivityPub side-effect suites:
  63 tests passed. Total: 278 tests, no failures.
- Strict Credo: all 70 configured checks on the changed `User` owner, zero issues.
- Formatting and warnings-as-errors compilation passed.
- The unchanged SideEffects owner and block regression file retain their exact
  native115 hashes. Native115's diagnostics were confined to `User`; resolving
  them closes that three-owner scoped strict gate, not the global lint gate.
- Five-file tested QA identity was checked directly after the run. Private
  PostgreSQL is stopped; no redundant restoration build was needed.

An initial broad query-transformation match failed its count guard before any
source was written. Query replacements were then bounded to balanced expressions
inside exact frozen functions. This own tooling correction is not counted as a
native runtime finding.

Source truth is `native-116-qualified-source-index.json`; executable results and
source guards are recorded in `native-116-qualification.json`. The original 44
diagnostics remain available in the immutable native115 evidence rather than
being erased or reclassified as successful analysis.

## Remaining scope

This checkpoint adds no runtime finding or regression count. It qualifies the
account owner needed by the two native115 block repairs. It does not implement
or advertise private block synchronization, prove cross-node cache convergence,
or change frontend APIs.

The remaining matrix comparisons, complete BE/FE tests, global strict gates,
dependency and vendor security, complete federation matrix, retained migration
and cache gates, B-to-A deployment and every accessible page ten-minute
browser/backend soak remain required. No production deployment is claimed.

Both changelogs are updated. One existing QA source, dependency and build tree
was reused, with one changed owner and four readonly fixtures. No full backups,
new build trees or production interactions were created. Only owned obsolete
native116 staging is removed after evidence capture.

<!-- end of UPSTREAM_MATRIX_USER_STRICT_QUALIFICATION_2026-10-06.md -->
