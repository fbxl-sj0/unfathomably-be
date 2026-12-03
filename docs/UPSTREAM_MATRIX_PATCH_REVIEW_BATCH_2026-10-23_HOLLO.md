# Implementation follow-up: Hollo acceptance-request security

Hollo `55879f5beb58c7ce604b13e3897cf596f058f0ca` was already reviewed in the
current-head receipts. This note records implementation of that review's
credential-boundary candidate, not a new commit review or matrix-head count.

## Disposition

- The live federation API client now requires HTTPS for public targets,
  permits HTTP only on loopback for local qualification, and does not follow
  redirects while sending bearer tokens. This closes the candidate identified
  in Batch 13 after finding that urllib's default opener followed redirects.
- Hollo's opt-in Markdown extensions and abbreviation rendering changes are
  product-specific and were not copied into the unrelated Pleroma renderer.
- Hollo's real-instance acceptance evidence is useful, but this reference did
  not provide enough implementation detail to claim equivalent external
  rendering coverage for Unfathomably.

## Progress

This implementation follow-up does not change any matrix review numerator.
Current-head receipts still require exact-SHA reconciliation against the
latest snapshot; the separate legacy ledger review is tracked independently.

## Qualification

Added a local Python regression test for HTTPS/loopback URL validation and for
refusing a redirect before a bearer token can reach the redirect target. It
must be run with the remaining qualification checks before deployment.
