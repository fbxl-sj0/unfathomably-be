# Upstream Matrix Patch Review: Current Heads Batch 3
Date: 2026-10-20

## Scope and count

This batch refreshed seven GitHub API results. Five were additional distinct
project heads beyond the 12-project refresh recorded in Batch 2; PeerTube and
WordPress ActivityPub repeated already-current heads. This is a head refresh
and a bounded patch review, not completion of those projects' full commit
histories.

The reliable overall remaining-work counts are still separate queues:

- 52 federation behavior lanes.
- 1,412 historical commit rows across 33 project streams; the commit-to-project
  and commit-to-receipt join is not yet reliable, so 1,412 is not a remaining
  commit count.
- Mastodon 2025 audit: 113 of 119 rows remain unmatched in the last recorded
  receipt join.
- Mastodon rolling seven-day audit: 76 of 110 commits remain unmatched.
- API/UI inventory: 206 stale candidates remain unverified, not confirmed bugs.

These numbers overlap and must not be added. The reference index currently has
221 unique SHAs but lacks repository identity on 210 rows, which prevents a
defensible single total for all remaining unique commits.

## Head refresh

- NodeBB: 900d99ea5ff9010d3cc9ab8d5bb9282760408080
- Lemmy: 714f08ed806202a09559b293ab36489910f3bf8b
- PeerTube: 1e499b13d1ef16d1be2b2707b3e09f750764c43f (same head as Batch 2)
- Fedify: 756933d07ed00530bfadf73e176563dcdeb4a7ed
- Ghost ActivityPub: ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3
- WordPress ActivityPub: 64be4face5610b4535f4eb38fe0536779af85182 (same head as Batch 2)
- Diaspora: f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5

## Patch-level dispositions

- NodeBB 740511cf0d30547e8aa4969721442e127ff91ab7 accepts an ActivityPub
  tag as either one object or an array when extracting Emoji metadata. The
  BE already normalizes singleton tag values and its transformer tests cover
  a singleton Emoji tag. No duplicate normalization change selected.
- WordPress ActivityPub aa65a64a683a4b97899fdf110d9d92d7ab16f099 skips
  unusable remote attachments. The BE already wraps singleton attachments,
  drops invalid normalized entries, and validates remote HTTP URLs before
  retaining an attachment. The WordPress-specific extraction and display
  limits do not transfer directly; no duplicate parser change selected.
- WordPress ActivityPub dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1 builds
  excerpts using WordPress's more marker and Gutenberg Details blocks. This
  is tied to WordPress rendering semantics and has no direct AP object
  equivalent selected.
- Fedify PR #1299 introduces request-scoped authentication evidence,
  actorless FeatureRequest authorization, and replay of the same JSON-LD
  context interpretation across queueing and dispatch. This is a substantial
  Fedify inbox architecture change, not a mechanical backport. Keep it as a
  dedicated security/design review; do not infer that our verifier has the
  same gap without a focused comparison.
- Lemmy f4ad406226c27ed16bcd98c9b6408934c9f00f00 moves vote policy to
  individual communities and federates the setting. This spans schema,
  migration, API, federation serialization, and vote authorization. Keep it
  as a product-level group workflow candidate, not a small backport.
- Mastodon be62bb07b306b17b2cd7298f5008d9886e337cfb rejects blank or
  malformed WebFinger subjects. The local inbound resolver comparison remains
  open; no change is made until the exact validation path is established.
- Ghost ActivityPub ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3 stops returning
  caught exception text in a failed post-delete response. This is a worthwhile
  error-disclosure comparison, but the local API equivalent has not yet been
  checked; do not count it as fixed.

## Result

Two patch behaviors are already covered locally, one WordPress-only excerpt
change has no direct port, and four concrete review items remain open: the
Mastodon WebFinger path, Ghost API error response, Fedify authentication/context
architecture, and Lemmy community voting policy. No application source was
changed in this audit-only batch, so no product changelog entry or deployment
is claimed.

## Corrections from the reconciled source-refresh ledger

The rolling seven-day Mastodon count is not 76 unmatched. The existing source
refresh ledger records 110 commits from the API, a checkpoint of 103, and
conflicting progress notes of 7/103 and 14/103. Reconcile exact SHAs before
publishing a remaining count. The 2025 Mastodon ledger likewise records 113 of
119 as previously open and calls for evidence reconciliation of six
dispositions; do not present that as 113 confirmed unreviewed commits.

The 1,412-row historical corpus and the 221-SHA reference index are separate
populations. The recorded 8/1,404 match split applies to the former; 210
repository identities missing applies to the latter. They cannot be blended.

The 51 source-backed lane heads are already discovered (plus one behavior-only
lane), so the seven API snapshots in this batch are refreshes of known project
heads, not progress toward head-discovery completion.

## Follow-up disposition, 2026-10-20

This section supersedes the earlier statement that all four comparison items
remain open.

- Mastodon `be62bb07b306b17b2cd7298f5008d9886e337cfb` is implemented in
  `ActivityPub.make_user_from_nickname/1`: malformed `acct:` subjects and empty
  actor URLs now stop before actor hydration. The regression test is present
  but has not run on this Windows toolchain; this is not yet a qualified
  release or a reconciled reduction in the Mastodon-2025 count.
- Ghost ActivityPub `ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3` has no local
  disclosure gap. The analogous admin status-delete path uses a generic 500
  fallback while detailed exceptions remain in server logs; no response-body
  change is needed.
- Fedify PR #1299's direct HTTP-signed actorless FeatureRequest behavior is
  covered: the inbox derives the requester only from a verified signer, binds
  the activity ID to that signer's origin, and validates the fetched collection
  owner. Proof-only or relayed actorless requests remain unsupported because
  the local proof verifier requires an explicit actor and actor-authorized
  assertion key. Do not infer a proof signer or widen inbox admission without
  a separate authenticated-principal design.
- Lemmy `f4ad406226c27ed16bcd98c9b6408934c9f00f00` remains a product-level
  candidate for per-community vote policy. A complete port would require
  persisted settings, API and UI workflows, federation representation, and
  enforcement on both local and incoming votes; no partial setting was added.

Fedify context replayability was already dispositioned: our verifier uses JCS
canonicalization and does not dereference arbitrary remote proof contexts, so
the context snapshot mechanism has no direct port. Fedify's WebFinger array
and null response-shape cases are also already rejected locally; focused
qualification is still pending. The actorless FeatureRequest/authentication
architecture in PR #1299 is a separate, larger review item. The Mastodon
blank-subject check remains unconfirmed and must be compared independently.
