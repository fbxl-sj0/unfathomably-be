# Upstream matrix patch review: BookWyrm, NeoDB, NodeBB

Review date: 2026-10-21

This review records current upstream evidence and candidate lessons. A source
change is not considered implemented until it is mapped to Unfathomably's
current behavior and has appropriate regression coverage.

## BookWyrm

Repository: `bookwyrm-social/bookwyrm`. The visible head was
`45c86b12d3475e1a0a52ccd25d40b1973a41f367` (2026-10-21), a locale merge.
Recent behavior changes were reviewed from PR patches:

- PR #4225 adds search within a user's book list by title, author, format,
  ISBN-10/13, OCLC, ASIN/AASIN, and ISFDB identifiers, with list sorting and
  direction controls. This is directly relevant to the Worlds books workflow:
  users need to find a book already on a shelf, not merely browse a feed. Map
  these fields to our catalog/search API and current FE before porting.
- PR #4223 adds discovery filters for list name, book, author, and whether a
  list is owned, saved, or followed, plus sorting by newest or most frequently
  saved. This is a strong workflow pattern for shared book lists and could
  inform other Worlds collections too.
- PR #4240 corrects the landing-page superlative rating count to count distinct
  local users with a non-null rating, and requires more than one actual rater.
  This prevents duplicate reviews or unrated review objects from inflating the
  aggregate. It is specific to BookWyrm's review schema; compare our own
  aggregate definitions before adapting it.
- PR #4244 resolves deleted statuses through subclass-aware lookup, then sends
  the user back to the associated book page or profile instead of leaving them
  at a deleted-status URL. This is useful UX for book review/comment workflows;
  the model lookup itself is Django-specific.

No BookWyrm behavior was ported in this pass. The search and discovery patterns
are candidates for a focused local Books workflow review.

## NeoDB

Canonical repository: `neodb-social/neodb`. The corrected current head is
`7c834971285b2cd243ae68ef6ccda018e267289b` (2026-10-20); the earlier
`neodb/NeoDB` lookup was an incorrect repository slug.

- `a945c3fa09b6a69e20daceb345d2de36700987b` changes remote actor refresh during
  account migration from an unsigned `httpx.get` to the existing ActivityPub
  `sign_get` helper. This is important for peers that require signed fetches
  and for preserving alias data during migration. Map to Unfathomably's
  asynchronous actor refresh and signed-GET pipeline; verify redirect behavior
  remains bounded and that the actor signing key is selected for the correct
  instance identity.
- `46d9c4251f98cd04ccf616518190903d54bcae9f` parses the podcast episode
  `last` cursor and ignores invalid or impossible timestamps rather than
  constructing a broken database filter. This is a resilience pattern for
  untrusted pagination input; compare the desired API contract before choosing
  fallback-to-first-page versus a client error.
- `7c834971285b2cd243ae68ef6ccda018e267289b` adds a recommendation-source
  selector (`self` versus `following`) that filters before applying the result
  limit, and a paginated endpoint to review and restore dismissed
  recommendations. The transferable product lesson is to let users understand
  why an item was recommended and recover dismissals, rather than repeatedly
  mixing sources or making dismissal opaque.
- `b5cb29296c51cb9946b2d5cf23852d822b8e48d8` adds opt-in Mastodon-compatible
  streaming through a separate ASGI service and publishes committed post and
  interaction changes. Unfathomably already has an established BE streaming
  architecture; do not copy the second-service topology without a measured
  scaling need. The transaction-aware event publication is the part worth
  comparing.
- `dc8ea89b88e451737c950d0594ba4289683fd6d6` polishes message header actions
  and mark-all-read UI; it is a product pattern, not a protocol behavior port.

## NodeBB

Repository: `NodeBB/NodeBB`. The current head seen in the API was
`acca7f3471abd1c9ad1748a982b2408afa9dda73` (2026-10-21).

- `1a90f8a4b530fae7d820aa5a66c9d41c9c4fabe7` normalizes category IDs to
  strings before crosspost authorization, moderator checks, category privilege
  lookup, flag permissions, and crosspost add/remove. This closes an
  authorization bypass caused by type-sensitive comparisons when the same ID
  arrived as a number versus a string. Map the invariant to every Unfathomably
  group/source permission boundary where IDs can arrive through JSON, route
  parameters, or compatibility APIs; do not assume Ecto casting covers all
  pre-query policy checks.
- `900d99ea5ff9010d3cc9ab8d5bb9282760408080` changes chat, post, and topic
  redirects so the helper treats them as internal redirects rather than
  external destinations. Compare the helper's boolean contract with our own
  redirects before using this change.
- `acca7f3471abd1c9ad1748a982b2408afa9dda73` moves topic tags into the topic
  hash read, avoiding a separate tags lookup in crosspost removal. This is a
  cache/query optimization specific to NodeBB's Redis data model.

## Implementation disposition

- Highest-priority source-mapping items: signed remote actor refresh during
  migration; canonical ID types before group/source authorization; and
  same-host validation across fetched ActivityPub actor/object URIs (see the
  separate GoToSocial review).
- Highest-priority user-workflow candidates: searchable/filterable book lists,
  explicit recommendation sources, and recoverable dismissed recommendations.
- No BE or FE source was changed in this review. No test, build, lint, or
  deployment was run. The upstream findings are not evidence that a local gap
  exists or that a candidate has been implemented.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_BOOKWYRM_NEODB_NODEBB.md -->
