# Upstream Matrix Remaining Work Snapshot - 2026-10-21

This snapshot separates audit bookkeeping from confirmed product defects. The
counts below describe distinct scopes and must not be added into one backlog
total.

## Current-head audit

- The refresh resolved 53 branch refs across 52 projects.
- Exact prior-head baselines exist for 22 refs: 15 were unchanged and 7 had
  advanced. The seven advanced heads have recorded dispositions.
- The other 31 refs have no exact predecessor baseline in the saved comparison.
  They need a receipt-level join to establish whether their current heads were
  substantively reviewed or merely mentioned in an audit file. Loops and
  WriteFreely, Wanderer, ActivityPods, and NeoDB now have exact current-head
  dispositions, leaving 26 of those
  heads without a substantive disposition in the current-head receipt.
- All 53 current SHA strings occur in at least one patch-review artifact. This
  proves an indexed mention, not a substantive disposition. Do not report
  53/53 patch-reviewed until the exact-ref join is complete.

## Historical commit ledger

- The historical corpus contains 1,412 unique repository/SHA rows.
- 806 rows are marked closed.
- 96 rows are marked open and 271 pending, for 367 explicitly open/pending
  dispositions that still need review or an evidence-backed status update.
- 239 rows have another status. Together, 606 rows are not marked closed, but
  this is not a count of defects or required code changes.
- Do not re-review the 806 closed rows unless new evidence identifies a
  specific regression or an incorrect disposition.

## Separate stale queues

These older snapshots overlap the historical ledger and are not included in
the counts above:

- Mastodon rolling-week snapshot: 110 of 122 candidates observed; 38 matched
  to review receipts and 72 not joined.
- Mastodon 2025 snapshot: 113 of 119 candidates were open in that older
  snapshot.
- Native API/UI revalidation view: the Oct 20 audit status records 206 open or
  requiring revalidation in the same 1,412-row window CSV.
- Reconcile that view by exact repository/SHA and accumulated row evidence;
  do not use the terminal-suffix totals as a substitute selector.

## Product qualification completed

- The frontend native-world deletion return path now has a direct regression
  for returning to the books library and restoring the detail route if deletion
  fails. The focused status-action and native-resolution suites passed 36/36
  tests on 2026-10-21.
- This closes a test-coverage gap only. The existing runtime path was unchanged;
  no product behavior, release version, or deployment changed.
- Exact current-head reviews reconciled this turn: Loops is a dependency-only
  `markdown-it` bump with no matching FE dependency; WriteFreely's IPv6
  transition-address SSRF fix is already covered by the BE public-address
  policy, pinned public destinations, and existing redirect/DNS-rebinding
  regressions. Wanderer's month-based notification exclusion has no FE
  equivalent; ActivityPods' avatar sizing is already covered by our upload
  budget; NeoDB's personal recommendation API has no matching engine in our
  explicit-search catalog. The BE tests were not executed in this
  reconciliation.

## Recorded code candidates, not yet confirmed defects

Recheck current source and focused tests before changing code. These entries
come from older work notes and may already have been repaired or qualified:

- Account-migration failure sanitization.
- Plain-text ActivityStreams `name` preservation.
- Attachment-cleanup query coverage.
- Lemmy queue and transport behavior.
- Inbound streaming frame-cap platform qualification.

## Next order

1. Reconcile the remaining 26 current refs against exact predecessor and patch-review
   receipts; do not repeat the seven dispositioned advanced-head reviews.
2. Inspect the five code candidates above and make changes only for confirmed
   gaps, with a focused regression for each accepted fix.
3. Normalize the 606 historical rows not marked closed into closed, pending,
   or explicitly deferred dispositions, keeping confirmed code defects
   separate from audit bookkeeping.
4. Refresh the three older queues separately and update their counts only from
   new exact-source evidence.

Source records: `UPSTREAM_MATRIX_HEADS_2026-10-21.csv`,
`UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_CURRENT_HEADS.md`, and
`UPSTREAM_MATRIX_WORK_QUEUE_2026-10-21.md`.

## 2026-10-21 update: Mutual-aid image-upload lane

- Dispositioned current Mutual-aid head `4071d5de07a7919fe61b39eea823df98f9793ee7`. This closes one exact-patch receipt in the 31-ref predecessor-baseline reconciliation queue: 6/31 have explicit exact-patch dispositions; 25 remain. The 31 missing predecessor baselines are still a distinct queue.
- Implemented a safe counterpart in canonical FE: byte-limit reduction for opaque PNGs with PNG transparency, GIF animation, SVG, failed canvas conversion, and non-beneficial output preserved. The media URL is released once browser decoding completes. Focused tests passed 8/8.
- Historical cross-project ledger remains 1,412 rows: 806 closed, 96 open, 271 pending, 239 other. These are review states, not a defect count, and do not add to the current-head queue.
- Focused ESLint did not return a captured exit status within the 30-second command window. No lint result is claimed. No deployment performed.
- Next: continue exact review of the 25 remaining predecessor-gap current refs, then normalize the independent 96-open historical ledger rows. Do not repeat Owncast release checks.
## 2026-10-21 source-candidate revalidation: attachment cleanup and account moves

- Rechecked the attachment-cleanup candidate against the current worker and tests. The worker bounds the object query, uses containment for the indexed lookup, protects retained media references, validates storage origins/keys, and retries failed storage deletion without discarding metadata. Existing worker/reference tests cover these paths; no additional patch was justified. Runtime qualification is still subject to the Windows `uname` dependency-build blocker recorded below.
- Fixed a separate account-migration defect in canonical BE: initial Move requests no longer serialize arbitrary internal failure terms into API JSON. Expected self-target and missing-`alsoKnownAs` failures now return explicit 422 responses; unexpected failures log only the reason type and return a generic 500. Added API-spec entries and two controller regressions.
- BE `mix format --check-formatted` passed for the controller, operation spec, and controller test. ExUnit did not start: compiling `:gun` fails because this Windows environment lacks `uname`; no test assertions ran. The FE focused Vitest result remains 8/8; focused ESLint has no captured exit status and is not claimed.
- Of the five previously listed source candidates, attachment cleanup is already implemented/test-covered, account-move sanitization is repaired but unqualified, and three candidates remain for direct review: plain-text ActivityStreams names, Lemmy queue/transport, and inbound streaming frame-cap qualification.
- Current-head receipt queue: 6 of 31 predecessor-gap refs now have exact dispositions; 25 remain. Historical 1,412-row ledger remains 806 closed, 96 open, 271 pending, 239 other; scopes overlap and are not defect totals.
- Canonical FE and BE sources/changelogs updated. No .41/social-a/social-b deployment. Next: review the three remaining source candidates, then continue exact review of the remaining current-head patches.
