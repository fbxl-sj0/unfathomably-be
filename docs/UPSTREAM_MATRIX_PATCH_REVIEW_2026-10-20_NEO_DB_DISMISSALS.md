# NeoDB recommendation dismissal review

Date: 2026-10-20

## Upstream change

NeoDB commit `7c834971285b2cd243ae68ef6ccda018e267289b` adds a source-filtered
recommendation endpoint and authenticated per-user dismissed-item history. The
dismissal list is paginated, ordered by dismissal time, isolated by user, and
supports restoring an item. The official patch also tests privacy, validation,
page boundaries, and query-count stability:

`https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b`

## Local adaptation

The cultural discovery panel already filters received NeoDB activity by source.
This pass adds a reversible hide/restore control for the signed-in user's local
view, persisted in the existing per-application user settings store. The saved
list is capped at 500 validated identifiers; reaching the cap blocks new hides
instead of silently evicting an older dismissal. Restoring one or all items
does not alter follow, block, mute, timeline, or ActivityPub state.

This is intentionally a client-side discovery preference, not a new ActivityPub
activity or a claim of parity with NeoDB's server-side recommendation API.

## Qualification status

- Added pure helper regression cases for malformed identifiers, deduplication,
  restoration, and the capacity boundary.
- FE tests have not yet been run in this batch.
- No BE runtime or database change was needed; the existing user settings API
  carries the private preference.
