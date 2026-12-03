# BookWyrm patch review: 2026-10-20

Scope: selected BookWyrm commits in the 2026-10-13 through 2026-10-20 window.
This is a focused patch review, not a declaration that the BookWyrm lane is
fully audited.

## Reviewed patches

- 7761705c78ec separates numeric ratings from written reviews in BookWyrm
  feed filters. Not ported: Unfathomably book shelves and catalogue writes
  intentionally do not emit timeline posts; review/feed filtering is a
  separate workflow and this patch does not establish a federation defect.
- fad15e4bacca excludes works without editions from suggestion and merge
  suggestions. Not ported: Unfathomably catalogue must show standalone works
  so users can create the first edition; it has no equivalent suggestion list.
- 1d8887bc8ece uses interoperable viaf instead of legacy viafId for author
  data. Applied: the native catalogue stores, exposes, validates, edits, and
  links numeric VIAF identifiers.
- 62e05b1e66ed maps Wikidata wdt:P214 into BookWyrm viaf edition property.
  Applied to Unfathomably work and edition records as well as author records.
- 6a4d0288af68 prioritizes exact user-name matches before trigram search.
  Not ported: it changes account search, not bibliographic catalogue search.

## Remaining work

- Review the remaining commits in this BookWyrm window and reconcile them
  against existing receipts before closing the lane.
- Run focused BE and FE tests; no live deployment was performed in this batch.

## References

- https://github.com/bookwyrm-social/bookwyrm/commit/7761705c78ec
- https://github.com/bookwyrm-social/bookwyrm/commit/fad15e4bacca
- https://github.com/bookwyrm-social/bookwyrm/commit/1d8887bc8ece
- https://github.com/bookwyrm-social/bookwyrm/commit/62e05b1e66ed
- https://github.com/bookwyrm-social/bookwyrm/commit/6a4d0288af68

## Cross-window janitor review

- BookWyrm PR #4081 (merged as `156c9b14553ba0b427dd668b1f8185afde49c8b0`)
  fixes concurrent export-cleanup completions. The first revision used an
  atomic counter update, but the final revision instead locks the job row
  while incrementing `completed_tasks` and deciding whether to complete the
  export. Its regression test runs ten completions concurrently and asserts
  both the final count and exactly one completion transition.
- Not ported directly: this is a Django export-job progress counter, and the
  current Unfathomably worker review did not identify an equivalent shared
  completion counter or user-visible completion transition. The reusable
  invariant is to serialize a read-modify-write decision and its one-time
  completion side effect in the same transaction; an atomic increment alone
  does not protect that decision. Revisit if a comparable multi-worker
  progress counter is added or found in a later worker audit.
- Reference: https://github.com/bookwyrm-social/bookwyrm/pull/4081

## Qualification result

- The targeted FE Vitest run started from the canonical FE checkout but remained at the runner banner without reporting tests or assertions; it was stopped to avoid an unbounded worker.
- The BE focused ExUnit test was not run because the known Windows dependency build path lacks uname; no assertion result is claimed.
- This batch was not deployed.
