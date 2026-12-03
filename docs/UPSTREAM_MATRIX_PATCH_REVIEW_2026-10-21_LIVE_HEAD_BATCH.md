# Live matrix head review batch: Mastodon, PeerTube, and BookWyrm

This batch refreshes three repository heads from their public GitHub APIs. It
does not refresh the remaining matrix repositories or close the separate
historical commit-receipt queues.

## Mastodon

- Current head: `27ecbb008640d06fe028d45efca7d6c11279c417`
- Commit time: 2026-10-21 14:10:45 UTC
- `caef1b44416e6ae0ffd91cff10b3d37359178402` (composer discard guard):
  applicable and adapted in FE. See
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_MASTODON_COMPOSER_INITIAL_TEXT.md`.
- `a7e88534b8b392029730670f4374155bfeb855ff` (remote-feed media filter):
  applicable and adapted in FE. See
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_MASTODON_REMOTE_MEDIA_FILTER.md`.
- `56c2f5ed2bda2aab316d05acf4d58948a58f97fa` (redesign discovery column):
  no direct port. Mastodon's advanced deck and DiscoveryPanel architecture is
  not present in Soapbox's fixed side-column layout; unconditionally adding a
  new column would change every multi-column route rather than fix a matching
  behavior. Reconsider only as a separately designed Unfathomably discovery
  workflow.
- `27ecbb008640d06fe028d45efca7d6c11279c417` (Renovate rule ordering): no
  product behavior to port.

## PeerTube

- Current head: `1e499b13d1ef16d1be2b2707b3e09f750764c43f`
- Head commit is a translation update; latest non-translation commit in the
  fetched window was `8788b1ad5a1409871bd26224f741b737165dc809` (RTMP crash for
  stream ID zero).
- `327f6697305026cd7afacb3e50075f2074fa46f8` preserves external publication
  ordering across PeerTube's own channel-import retries. No direct port: this
  code path imports media from external providers, unlike our ActivityPub
  collection ingestion.
- `5a497906d73a8d7b2f733c4062ea5fe737df610c` exposes scheduled live streams
  in PeerTube's own browse API and prevents duplicate rows when one live has
  several schedules. It does not change the federated object contract, so it
  is not directly portable as a protocol patch.
- `f780e64289aaf5546cdd5e9c0d0ca4df3e37f528` adds a substantial PostgreSQL
  secondary-read router, lag monitor, and recent-write routing. The transferable
  lesson is to pair replica lag bounds with read-after-write affinity and
  telemetry. Defer implementation: this requires an explicit Ecto/HA topology
  and consistency design, not a second connection string alone.
- RTMP ingest handling and PostgreSQL routing are not currently implemented by
  this patch batch.

## BookWyrm

- Current head: `45c86b12d3475e1a0a52ccd25d40b1973a41f367`
- Head commit is a locale merge. The recent search-within-list work from PR
  #4225 is applicable as a workflow pattern and is adapted in the saved Worlds
  library. See
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_BOOKWYRM_LIST_SEARCH.md` for exact
  supported fields and the current 200-item-response limitation.

## Qualification

- Composer reducer tests: 50 passed; file-scoped strict ESLint passed.
- Saved Worlds library behavior tests: 4 passed; file-scoped strict ESLint
  passed after correcting two indentation findings.
- Remote media-toggle component: file-scoped strict ESLint passed. No dedicated
  UI test was added for that button.
- No full FE build, BE runtime qualification, canonical-tree synchronization,
  or deployment was performed in this audit batch.
