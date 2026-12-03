# Current Matrix Head Review: Batch E

Date: 2026-10-22

This batch records exact upstream head changes reviewed against the canonical
Unfathomably BE/FE source. It distinguishes an actionable local workflow gap
from security patterns that need more counterpart analysis. No product source,
product changelog, tests, build, or deployment changed in this batch.

## Friendica: remote PeerTube item interaction

Reviewed `friendica/friendica` commit
`bb2d5a74f489854436c76abefb8dc7dd9b452159`:

- Official commit: <https://github.com/friendica/friendica/commit/bb2d5a74f489854436c76abefb8dc7dd9b452159>
- Adds a fallback from contact/actor resolution to Friendica's existing remote
  item resolver when the submitted interaction URL is not an account.
- Local evidence: `test/pleroma/web/twitter_api/remote_follow_controller_test.exs`
  currently expects a status URL passed to `/ostatus_subscribe` to end at the
  generic `/notice/` error route. The FE has a local `/posts/:statusId` route.
- Disposition: actionable workflow improvement. After actor lookup fails, the
  local controller can use the existing native-object resolver and redirect
  only a visible, resolved status to the local post route. Keep native resources
  as resources and do not manufacture a `Create` activity.
- State: implementation pending; no production or test code changed.

## Mastodon: warning-preset migration

Reviewed Mastodon head `559688e153ce3a50b26e327bfe488743da99f3dc`, dated
2026-10-22:

- Official commit: <https://github.com/mastodon/mastodon/commit/559688e153ce3a50b26e327bfe488743da99f3dc>
- Makes `account_warning_presets.action_category` default to `all_actions` and
  non-null, and removes the follow-up NULL backfill from the migration.
- Disposition: no direct port identified. This repository does not have the
  same warning-preset table/workflow. The migration is scoped to that schema;
  it is not evidence that unrelated local migrations can safely drop their
  data transformations.

## GoToSocial: same-host dereference checks

Reviewed official GoToSocial head `311cecaeb6e302509c847d20e21185a7ec41d28d`,
dated 2026-10-21:

- Official commit: <https://codeberg.org/superseriousbusiness/gotosocial/commit/311cecaeb6e302509c847d20e21185a7ec41d28d>
- Adds punycode-aware host comparison. Account dereferencing checks the
  requested/original URI against the resolved account URI and URLs. Status
  dereferencing checks the final status URI, URL, and every `attributedTo` URI.
- Local evidence: ActivityPub object and activity actor-origin checks already
  compare host identity; the local validation tests accept Unicode/punycode
  equivalents. Event attribution has a separate ownership rule and rejects
  cross-host claims.
- Disposition: do not transplant the blanket `attributedTo` same-host rule.
  Native group and multi-actor semantics need per-object review; rejecting all
  cross-host attribution could discard valid federation. The local actor/object
  origin checks remain the portable security boundary identified so far.
- State: no code change. A narrower account URL/canonical-ID mismatch audit
  remains open; this batch does not establish full parity.

## PeerTube 8.3.1 security screen

Official release notes/advisories reviewed:

- <https://docs.joinpeertube.org/CHANGELOG>
- <https://github.com/Chocobozzz/PeerTube/security/advisories/GHSA-r8wm-f869-fpw3>
- <https://github.com/Chocobozzz/PeerTube/security/advisories/GHSA-xgcr-r7cv-7xhv>
- <https://github.com/Chocobozzz/PeerTube/security/advisories/GHSA-4hwq-4jr6-w3gg>
- Advisories cover uncapped ActivityPub graph/array work, outbound fetches that
  bypassed PeerTube's SSRF guard, and protected-video metadata exposure.
- Local transport tests already cover production private-destination denial,
  DNS rebinding, address-family edge cases, redirect/alternate private-address
  refusal, and bounded document transitions. The local JSON-LD proof code does
  not dereference arbitrary contexts. Existing native-resource tests cover
  stale-cache privacy, blind addressing, and tombstones.
- Disposition: partial coverage only. The exact WebFinger request policy and
  each ingestion array/graph bound have not been reconciled to the advisory's
  sinks. The protected-video routes also need a direct endpoint-by-endpoint
  counterpart comparison. Do not claim these advisories are fully cleared.

## Next

1. Implement and test the Friendica-inspired public-status fallback in the
   remote-follow workflow, preserving actor-follow behavior and resource
   visibility rules.
2. Finish the PeerTube advisory-to-local-sink review, including WebFinger
   transport options, ActivityPub complexity limits, and metadata endpoints.
3. Continue exact current-head patch reviews for the remaining matrix projects.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_CURRENT_HEAD_BATCH_E.md -->
