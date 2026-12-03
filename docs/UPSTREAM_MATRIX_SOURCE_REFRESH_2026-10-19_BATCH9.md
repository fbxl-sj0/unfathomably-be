# Upstream matrix source refresh, 2026-10-19, batch 9

## BookWyrm series federation

The series ActivityPub work merged by PR #4137 makes `Series` an actorless,
shared catalogue record and represents membership through `SeriesBook`.
Unfathomably already recognizes both object families, preserves `seriesBooks`
and `seriesIds`, and renders series metadata in its book workflows. Actorless
fetched editions were already covered, but actorless `Series` collections did
not have a regression case. Added a focused pipeline test to ensure a fetched
BookWyrm Series is stored as a collection resource and does not create a
timeline activity. No production or FE behavior change was needed.

## Mobilizon

Canonical repository resolved through the Framagit API as
`https://framagit.org/kaihuri/mobilizon`, default branch `main`. Its latest
commit in the checked history is `f2590486` from 2026-09-30, outside the last
seven days.

- `1bf5107a` changes fixture avatar URLs to null while reverting a `tz_world`
  dependency upgrade and adjusting test dependency compilation; the diff has
  no new production avatar-serialization logic to port.
- `b00757c2` raises remote-media download timeouts and adds five retries with a
  fixed delay. Unfathomably keeps remote fetch work bounded and asynchronous;
  copying the longer synchronous timeout/retry policy would increase queue and
  worker pressure rather than repair an observed gap.
- `ff6cf4a0` removes a migration that had deleted the actor `todos_url` field
  after that omission broke federation. This reinforces preserving extension
  actor data where supported, but there is no equivalent Mobilizon todo URL
  field or workflow in this backend to patch here.
- `949544f3` reverts an event-picture ownership restriction that caused a
  regression in Mobilizon's own event update flow. This is not a reason to
  weaken Unfathomably's separate local-upload ownership checks.

Framagit's HTML commit patch endpoint was protected by Anubis, so the API
commit-diff endpoint was used for the source review. No direct production
change was justified from these commits.

## Mobilizon current-head confirmation - 2026-10-20

The official Framagit repository API still reports
`f2590486f6ee056f01fa05412a16f9a08c65357e` as the `main` head, committed
2026-09-30. This confirms that no newer Mobilizon commit is available for the
current audit window. It is a source-head check, not a patch review of older
commits.
