# Upstream Matrix Patch Review, 2026-10-19, Batch 42

## NeoDB

- Reviewed NeoDB PR [#1805](https://github.com/neodb-social/neodb/pull/1805),
  merge commit `4064e4d93589f796e6aada724f6769543d956dd9`.
- The change adds user-managed, per-application webhooks for private journal
  changes. Its useful architectural lessons are after-commit delivery,
  minimal queued identifiers, bounded delivery, and rechecking authorization
  and subscription state at execution time.
- Unfathomably does not add that separate user-managed webhook product in this
  batch. It would introduce new URL validation, secret management, user-facing
  API, and privacy boundaries that need an independent design and threat model.
- Applied the safer transferable lesson to existing administrator webhooks:
  account-created and report-created events are queued through Oban so an
  enclosing database transaction commits before external delivery can begin.
  Workers carry only webhook and object IDs, re-check current webhook
  enablement/subscription, load the committed object, and make one best-effort
  attempt. The configured concurrency limiter now bounds the actual HTTP
  callback, not merely task creation. Delivery failures remain secret-safe and
  do not retry indefinitely.
- Added coverage for transaction rollback and delivery failure handling. The
  focused BE formatter completed successfully. It emitted non-fatal local
  `git describe`-without-tags and development-mode notices. The BE test suite
  was not rerun because this Windows environment fails during native `:majic`
  setup before reaching test assertions; run the focused webhook tests in the
  project's supported POSIX build environment before deployment.
- FE changes and production deployment are not applicable to this backend-only
  improvement. No live service was changed.

## Owncast reconciliation

- Closed the source-version ambiguity on the canonical upstream target:
  `owncast/owncast:0.3.0` is the current target. Upstream v0.2.5 is a real
  older release; `0.25` is ambiguous shorthand, not another source copy.
- Preserve the reconciled canonical Owncast work documented in
  `UPSTREAM_OWNCAST_RECONCILIATION_2026-10-19.md`; do not restart this decision
  unless new primary-source evidence contradicts it.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH42.md -->
