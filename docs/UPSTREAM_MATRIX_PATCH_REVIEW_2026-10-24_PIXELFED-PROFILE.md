# Pixelfed profile-pin and sensitive-media review

Scope: the two follow-ups recorded with the Pixelfed matrix review. This is a source-path audit, not a live Pixelfed account test.

## Profile-pinned posts

The FE account timeline enables pinned posts by default, fetches the account's featured timeline separately, and prepends those entries to the ordinary profile timeline. Its request uses the Mastodon-compatible `pinned=true` account-status parameter. In the BE, the account-status controller preserves that filter and the ActivityPub query derives pinned object IDs from the target profile before filtering. The source also caps imported remote featured items.

Existing BE tests cover pinned-status filtering and private-pin visibility. Separate ActivityPub tests cover embedded featured snapshots and collection-envelope parsing. This makes the source workflow present; the local test suite could not be run on this Windows host due the missing native header dependency recorded in the Hollo advisory review.

## Sensitive-media presentation

The BE status view derives the Mastodon `sensitive` flag from the ActivityPub property and the `nsfw` hashtag. The FE status/media presentation uses that flag and spoiler text to apply its sensitive-content policy; focused status-media policy tests exist.

## Disposition

No code change is justified by these two observations alone. Source-level paths are implemented, but an authenticated live Pixelfed profile with pinned and sensitive media has not been qualified end to end. Keep that runtime check open in the matrix rather than marking it passed based on source inspection or test-file presence.