# Iceshrimp JavaScript patch review, 2026-10-19

## Source identity

- Canonical repository: `iceshrimp/iceshrimp` on `iceshrimp.dev`, branch `dev`.
- Reviewed head: `feee759dc4e8b54c96917a82da654589f490c5cb` (2026-10-18).
- This is separate from `iceshrimp/Iceshrimp.NET`; the latter's head and
  October patch window are reviewed in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_ICESHRIMP_NET.md`.
- The public web UI and API endpoints served sign-in HTML, but Git transport
  returned the canonical commit and its parent. The complete patch was
  inspected from an isolated, shallow, blob-filtered repository cache.

## Patch behavior

The commit removes the configurable `secureMode` database setting and its
admin UI, then requires a valid HTTP Signature for ActivityPub fetches across
the actor, note, activity, collection, follower, following, and outbox routes.
It also changes those ActivityPub responses to `private, max-age=0,
must-revalidate`, rather than making cache policy conditional on `secureMode`
or `privateMode`.

## Disposition

No blanket port is selected. Unfathomably already exposes configurable
authorized-fetch policies instead of forcing every deployment to require
signatures for every public ActivityPub fetch. That preserves public actor and
object discovery for peers that do not sign GET requests. Signed-fetch modes
remain available for deployments that need them; when a response is redacted
under authorized fetch, the local HTTP-signature plug marks it private and
`no-store` so shared caches cannot expose the redacted representation.

Making every AP fetch signed and every AP representation non-cacheable would
trade away substantial interoperability and cache efficiency without fixing a
gap in the configurable local policy. The Iceshrimp change is therefore
reviewed and explicitly not copied; it is not an unresolved security finding.

## Scope

This closes the previously open Iceshrimp JS patch-review item. It does not
close the matrix-wide latest-head reconciliation or claim the remaining
repositories have all been patch-reviewed. No product source, test, build, or
deployment changed in this review.
