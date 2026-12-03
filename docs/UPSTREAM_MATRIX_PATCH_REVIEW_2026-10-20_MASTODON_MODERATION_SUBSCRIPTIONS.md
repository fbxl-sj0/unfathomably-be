# Upstream Matrix Patch Review: Mastodon Moderation Subscriptions

Date: 2026-10-20

## Reviewed source

- Mastodon commit [`23068bd741dbd960590ea51609ae946c75f2b81a`](https://github.com/mastodon/mastodon/commit/23068bd741dbd960590ea51609ae946c75f2b81a), which adds moderation-list subscriptions, advisories, admin suggestions, application/retraction services, scheduling, persistence, and admin UI.
- The service files were checked both at the commit and at current `main`; the defects below remain present in the current source as of this review.

## Findings

- The retraction service's limited-federation branch passes an undefined `domain_block` when logging an `DomainAllow` removal. Its ordinary branch assumes the `DomainBlock` lookup succeeded before dereferencing it. Both paths can fail when a retraction is applied to a missing row.
- The same retraction service calls the misspelled `mmoderation_suggestion.mark_as_applied!`, so successful retractions cannot complete their transaction.
- The list processor collects retractions for both `DomainAllow` and `DomainBlock`, but its automatic retraction handler always looks up and unblocks a `DomainBlock`. Allow-list removals therefore do not have a correct automatic path.
- The CSV synchronizer reads at most `ROWS_PROCESSING_LIMIT + 1` rows, then treats the resulting subset as a complete successful list and deletes stored advisories absent from that subset. A larger valid list can therefore be truncated and cause valid entries to be removed. The current implementation does not reject that partial snapshot before reconciliation.

## Local disposition

- Review is complete; no portion of this 68-file feature is being ported in this batch. Unfathomably does not have the subscription/advisory/review data model needed to preserve source priority, manual decisions, and explicit retraction semantics. Recreating the whole feature as a narrow source-list fetch would risk silently changing federation policy.
- The upstream admin-review workflow is a useful product-design candidate, but any future implementation must first define source trust, bounded complete-list parsing, last-good snapshot retention, conflict and priority rules, per-change audit history, approval for destructive actions, and distinct block-versus-allow retraction behavior.
- No local runtime defect was established by this commit. This is a completed no-port disposition, not an implementation or qualification claim.

## Matrix accounting

- This closes the previously partial review of this Mastodon commit only. It does not close the seven-day Mastodon lane or any other repository lane.
- No test, build, or deployment was run for this source review.
