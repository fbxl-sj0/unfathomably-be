# Upstream matrix patch review, 2026-10-20, batch 81

## Wanderer, current Oct 17 head

- `298d3369354862d96bd1f769880a047ca90e2b2e` removes an accidental month
  cutoff from year-round notification listing. This is a PocketBase-specific
  query defect; no analogous calendar cutoff was identified for Unfathomably.
- `0f29311ce049079284965f72432aaf3b25ff08b7` preserves single attachment
  arrays on outgoing wire data and accepts a single incoming object. Local
  drafts already store attachments as lists; incoming ActivityPub normalization
  accepts both maps and lists and validates HTTP(S) URLs. No duplicate change.
- `6a5c578ca3441233800cb333c16e0b98f1a81a04` bounds plugin sync batches and
  reference queries while preserving opaque provider IDs. This is specific to
  Wanderer's executable plugin import system; it is not a direct ActivityPub
  collection port.
- `319a6d4151227d33616dfeec50145661d713c922` adds structured warnings for
  inbox processing and notification-email failures while preserving its
  verified-activity acknowledgement. Unfathomably processes verified inbox
  deliveries through an asynchronous Oban worker with its own retry/cancel
  classification, so changing HTTP acknowledgement behavior is not a direct
  transplant.
- The older Wanderer private-trail IDOR fix concerns dedicated
  `/api/v1/activitypub/trail/:id` and comment routes. The local search found no
  equivalent native trail/comment endpoint; its native-discovery code only
  constructs remote Wanderer URLs for resolution.

## NeoDB, current Oct 20 head

- `7c834971285b2cd243ae68ef6ccda018e267289b` adds recommendation source
  filtering and persisted dismissals. The source filter for cultural activity
  discovery already exists locally. A local dismissed-recommendation feature
  would need explicit per-user state; it must not be emulated with global mute
  or block state, so it remains a product-level follow-up rather than a
  superficial port.
- `dc8ea89b88e451737c950d0594ba4289683fd6d6` adds bulk message-read UI and
  endpoint behavior. Unfathomably already exposes the bulk conversations-read
  route, backend operation, and frontend control; no duplicate change.
- `46d9c4251f98cd04ccf616518190903d54bcae9f` parses and rejects malformed
  podcast timestamp cursors instead of passing arbitrary strings to the ORM.
  No matching public `?last=` timestamp cursor was located in the searched
  Unfathomably controller paths; its existing keyset APIs use validated IDs.

## Other current heads

- Flohmarkt's current Codeberg head is Sep 10, 2026. The latest commit fixes a
  tag-cloud UI update and the adjacent commits are marketplace UI fixes; this
  head has no newer October ActivityPub behavior patch.
- Castling.club's current GitHub head is Jun 9, 2026 and its latest commits
  are dependency upgrades, with no newer chess-workflow patch in the queried
  history.

This batch adds no runtime changes. Source links: Wanderer
`https://github.com/open-wanderer/wanderer`, NeoDB
`https://github.com/neodb-social/neodb`, Flohmarkt
`https://codeberg.org/flohmarkt/flohmarkt`, and Castling.club
`https://github.com/stephank/castling.club`.
