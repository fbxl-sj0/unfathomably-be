# Exact-Head Patch Review: NeoDB, snac2, Mobilizon, and PeerTube

Review date: 2026-10-21

This receipt records current official-head dispositions from this pass. It does
not alter the historical SHA ledger or claim that all matrix heads have been
reviewed.

## NeoDB

- Commit: `7c834971285b2cd243ae68ef6ccda018e267289b`.
- Adds a personal recommendation source filter (`self` versus followed users),
  a paginated list of dismissed recommendations, and fixes page-count
  calculation to use the requested page size.
- These endpoints require an authenticated NeoDB user and operate on NeoDB's
  own recommendation records. Unfathomably's cultural discovery is not linked
  to a NeoDB account. The FE already stores its local cultural-activity
  dismissals in account settings and lets the user restore hidden entries, so
  the API is not a compatible replacement or a safe direct port.
- Disposition: no code change selected. Revisit only with an explicit NeoDB
  account-linking/product design; do not silently create or request a second
  identity.

Primary source:
https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b

## snac2

- Commit: `b987757ecfdba0346a4f3b80c6f19175ead8d916`.
- Removes an experimental branch that treated a `video/mp4` link as a PeerTube
  attachment. The upstream author explicitly reverted the earlier workaround
  as worse.
- Canonical BE has a broader `Transmogrifier.fix_attachments/1` normalization
  path, with regression cases for PeerTube `video/mp4` URLs in
  `test/pleroma/web/activity_pub/transmogrifier/note_handling_test.exs`. Its
  PeerTube Video-object coverage also preserves typed stream links in
  `test/pleroma/web/activity_pub/transmogrifier/video_handling_test.exs`.
- Disposition: no code change selected. Preserve typed Video objects and their
  link metadata; do not replace them with a generic bare MP4 attachment.

Primary source:
https://codeberg.org/grunfink/snac2/commit/b987757ecfdba0346a4f3b80c6f19175ead8d916

## Mobilizon

- The official GitLab project API resolves the current head to
  `f2590486f6ee056f01fa05412a16f9a08c65357e` in `kaihuri/mobilizon`.
- The commit prepares version `5.2.5-RC1` in Mix/npm metadata and corresponding
  version assertions in admin-view tests. It changes no event federation or
  participation behavior.
- Disposition: no patch selected.

Primary source:
https://framagit.org/kaihuri/mobilizon/-/commit/f2590486f6ee056f01fa05412a16f9a08c65357e

## PeerTube

- Current head: `1e499b13d1ef16d1be2b2707b3e09f750764c43f`.
- The head is titled “Update translations”; the inspected patch changes client
  locale catalogs, not ActivityPub behavior.
- Disposition: no BE/FE federation patch selected.

Primary source:
https://github.com/Chocobozzz/PeerTube/commit/1e499b13d1ef16d1be2b2707b3e09f750764c43f

## Follow-up

The latest NeoDB recommendation API suggests a future opportunity only if
Unfathomably deliberately supports linking a NeoDB account. For current work,
continue exact-head reviews and separately verify the successful-empty remote
group preview UX noted in the Bonfire receipt.
