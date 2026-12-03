# Upstream matrix patch review: 2026-10-19, batch 7

This note records a focused review of recent BookWyrm changes. It is additive;
the existing audit dump and source-refresh notes remain intact.

## Reviewed source changes

- BookWyrm `67adbe9d5a98f271975753a6f38fdc6624cda7bb` (last-edited book data,
  including source commits `f57a3e400b99258d0649af246b7924b375690728` and
  `266b4a43d5dec17cb3844931041e9175e7b57ce3`): book editors persist and display
  `last_edited_by`. This belongs to BookWyrm's shared book-catalogue editing
  model; Unfathomably has no equivalent collaborative book-edit form or
  attribution contract, so no direct port is justified yet.
- BookWyrm `4fd70d48b595689748c1b0e768d40b35b81f6aa9` (avoid duplicate scans
  when edition rank changes, with source commits
  `570ea680910127498a10fac4447ffc7ddcb8d862` and
  `f62274133743719b86cfb6a906149e1fe8d80598`): prevents an unrelated edition
  ranking write from scheduling repeat merge checks. The local catalogue does
  not use BookWyrm's edition-rank signal path; no analogous trigger was found in
  this slice.
- BookWyrm `73b20212f6f65f2232f551c06319f40f08b88fb5` (one duplicate merge per
  task, with source commits `4705ca2c3fa2d09ef0ae27def9b0f03b8b832aa0`,
  `bd934876bbff3fe55f12f61a3263f6e5b9414460`, and
  `5ed74d186990f34866295351c1ef0c001e2149a0`): isolates merge jobs on a
  dedicated Celery queue. Unfathomably's database janitors use bounded,
  set-based SQL pages, persistent cursors, and a shared cleanup lock. Enqueuing
  one job per row would inflate `oban_jobs` and replace efficient batches with
  high-volume work items, so this pattern is not copied directly.
- BookWyrm `332c89dd3e1c092226b52b4713dca1964ddc4a87` (exact account match
  before trigram search, source commit
  `6a4d0288af68389ffc5e5931d4e154b4b7c49648`): potentially relevant to local
  identity discovery, but its Django username-query path is not the same as
  ActivityPub handle resolution. Keep this item open until the corresponding
  Unfathomably search path is compared directly; no speculative change made.
- BookWyrm `e44aa81aad5a4be9fea2ac18040f769a00243f0a` (separate timeline
  filtering for ratings and reviews, source commits
  `7761705c78ecb3a961c9e00c7821943b4a679620` and
  `2271bdc871383f4a3bbe90f0f0c92d1d03027bcb`): a useful workflow distinction.
  The FE already recognizes Rating separately from Review and renders native
  book ratings, but this review did not trace per-user filter persistence or
  feed-query contracts. Retain as a frontend follow-up rather than introducing
  an incomplete filter in this backend-focused batch.

## Qualification status

- The Gancio unnamed-Place compatibility repair is in canonical BE source, has
  a focused regression, and is recorded in the BE changelog. Its test is not
  qualified: native Windows first lacked `uname`; the short-path retry reached
  dependency compilation but `majic` requires POSIX `arpa/inet.h`. WSL is not
  installed. Do not report this as a passing test.
- The first native-make attempt was interrupted after path-with-spaces parsing
  caused recursive warning output. It was stopped, and a subsequent process
  check found no remaining make/compiler processes. The short-path retry's
  temporary drive mapping was removed.
- No FE source changed and no deployment was attempted. The protected live
  migration/guardian/supervisor boundary remains untouched.

## Sources

- [BookWyrm last-edited patch](https://github.com/bookwyrm-social/bookwyrm/commit/67adbe9d5a98f271975753a6f38fdc6624cda7bb)
- [BookWyrm fewer-scan-tasks patch](https://github.com/bookwyrm-social/bookwyrm/commit/4fd70d48b595689748c1b0e768d40b35b81f6aa9)
- [BookWyrm merge-task patch](https://github.com/bookwyrm-social/bookwyrm/commit/73b20212f6f65f2232f551c06319f40f08b88fb5)
- [BookWyrm exact user-search patch](https://github.com/bookwyrm-social/bookwyrm/commit/332c89dd3e1c092226b52b4713dca1964ddc4a87)
- [BookWyrm rating-feed filter patch](https://github.com/bookwyrm-social/bookwyrm/commit/e44aa81aad5a4be9fea2ac18040f769a00243f0a)

## Accounting correction from canonical audit receipts (2026-10-19)

All five BookWyrm areas above were already covered by prior patch-level receipts: last-editor provenance, edition-rank scan suppression, per-item dedupe jobs/queue, exact account search, and the distinct Rating-vs-Review feed filter. See `UPSTREAM_MATRIX_DELTA_2026-10-19_BATCH2.md`, `UPSTREAM_MATRIX_CONTINUATION_2026-10-18.md`, and `UPSTREAM_FEDERATION_MATRIX_DELTA_AUDIT_2026-10-19.md`. This batch contributes zero new BookWyrm commit reviews and must not be counted as new coverage. It remains useful only as a duplicate-detection correction.
