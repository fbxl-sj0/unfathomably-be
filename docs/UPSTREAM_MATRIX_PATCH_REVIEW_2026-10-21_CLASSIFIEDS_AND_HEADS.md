# Matrix current-head review: classifieds, discovery, and protocol peers

Date: 2026-10-21

This is a bounded current-head review of the commits listed below. It does not
close the remaining matrix or historical commit ledger.

## Flohmarkt

- Current head: `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (2026-09-10).
- The commit keeps the `tag-cloud` container in the item template when an item has no tags. Flohmarkt's client-side tag-add flow otherwise has no DOM target for the first tag.
- Local FE disposition: marketplace discovery represents remote listing tags as data. The targeted FE source search did not find an equivalent editable tag-cloud, so this template-specific change has no direct port. Revisit if local listing editing gains inline tag mutation.

## NeoDB

- Current head: `7c834971285b2cd243ae68ef6ccda018e267289b` (2026-10-20).
- Adds a source filter for personal recommendations, a paginated dismissed-recommendation list, and computes page count using the effective requested page size rather than the default.
- Disposition: useful product and pagination patterns, but no matching local recommendation API was established in this pass. Do not add a partial endpoint without the recommendation, dismissal, and authorization lifecycle.

## Lemmy

- Current head: `c863b1605468662a3aaeae966e57447f9c90c35a` (2026-10-21).
- Removes a custom TLS verifier that accepted every database certificate and uses a root certificate store instead.
- Disposition: security-relevant. Do not copy the Rust verifier implementation into the Elixir service; verify Postgrex's effective production TLS options in a dedicated database-configuration review before proposing any transport change.

## Discourse

- Current head: `3d9c0f69102ca88a524620e0fe0e56ff0514345e` (2026-10-21).
- Applies hidden-revision range authorization to the anonymous raw-post-revision endpoint, with a regression proving that hidden content is not exposed through a later visible revision.
- Disposition: the privacy invariant is sound. No equivalent local raw edit-history endpoint was identified in this pass, so there is no direct endpoint change to port.

## Other refreshed heads

- PeerTube `1e499b13d1ef16d1be2b2707b3e09f750764c43f` updates translations only.
- Pixelfed `b19607f1315b45aead25bc827c5e691a62317894` updates its version and dependency/workflow metadata; the inspected diff shows no federation behavior change.
- Ghost `c6cebcd2221e7492c5c84aa1c90411a421977118` scopes automation triggers to membership-started events; the adjacent commits add automation trigger types. These are Ghost product lifecycle changes, not ActivityPub behavior.
- Bonfire `66f7354e8bea6dc22d17879f66da832ed6e1f2d4` is dependency maintenance; Castling.club `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` is dependency maintenance.
- Streams `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26` is a release merge; no newer code diff was established here.

## Primary-source commits

- [Flohmarkt first-tag rendering fix](https://codeberg.org/flohmarkt/flohmarkt/commit/87ac2c47de3eb2152b48bad1cb87e8b259c3d446.patch)
- [NeoDB recommendation source and dismissal API](https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b)
- [Lemmy database TLS verification](https://github.com/LemmyNet/lemmy/commit/c863b1605468662a3aaeae966e57447f9c90c35a)
- [Discourse hidden raw-revision authorization](https://github.com/discourse/discourse/commit/3d9c0f69102ca88a524620e0fe0e56ff0514345e)
- [Mastodon media-modal and scroll-container fix](https://github.com/mastodon/mastodon/commit/9390d7d2f285926260c3c5c0b4fd06c726aebc70)

No source change was made for these peers in this review note; the only runtime change in this continuation is the separately recorded FE reply-visibility label. No tests, builds, or deployment were run.
