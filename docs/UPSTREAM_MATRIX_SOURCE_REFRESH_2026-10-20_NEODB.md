# Upstream Matrix Source Refresh: NeoDB

Review date: 2026-10-20

## Source and current head

NeoDB's official development guide points to `neodb-social/neodb` on GitHub.
The official default-branch API returned
`7c834971285b2cd243ae68ef6ccda018e267289b` at the head on 2026-10-20.
The latest ten commit entries were screened.

## Patch-level findings

- `7c834971285b` adds a source selector to personal recommendations and filters
  dismissed items before applying the limit. This is a useful discovery UX
  pattern, but it depends on NeoDB's personal recommendation and dismissal
  models. Unfathomably's federated-target catalog does not currently expose
  that same recommendation contract; no API was added by analogy alone.
- `46d9c4251f98` parses the podcast `?last=` value before passing it to the
  ORM, so malformed timestamps fall back to the first page rather than raising
  a server error. This is specific to NeoDB's HTML podcast-episode cursor. It
  is a reminder to audit local cursor inputs, not evidence that all local
  timeline and source cursors have the same defect.
- `a945c3fa09b6` signs the remote actor refresh used to retrieve migration
  aliases such as `alsoKnownAs`. The local tree contains signed-fetch support in
  the object fetcher and an asynchronous user-refresh worker, but the worker's
  test only covers job deduplication and timeout. This does not prove that the
  migration-identity refresh path uses signed GET when a peer requires it.
  Keep this as an open BE call-path review. If that path is unsigned, add a
  narrowly scoped signed retry while preserving the existing public-URL,
  redirect, and response-validation guards.
- `c47b0fd5939b` adds a PostgreSQL `(author, -id)` index for a status query and
  removes an unused full-history prefetch. This may have a local performance
  analogue, but no index should be added until the corresponding local query,
  existing indexes, and a representative `EXPLAIN` plan are compared. A
  redundant index would consume disk and increase write cost.

## Remaining entries in the ten-commit window

- `dc8ea89b88e4` is message-header and mark-read UI work; no federation
  contract change was identified from its subject-level screen.
- `5a6fd10bd628` is a translation update.
- `0f942e94ae9d` is dependency maintenance; dependency-security review is a
  separate task from this matrix behavior pass.
- `5d8a4245bd43` and `8fa96bfcb05b` are type-checking fixes.
- `b5cb29296c51` adds an opt-in dedicated Mastodon streaming service. The
  local backend already has WebSocket streaming, and copying NeoDB's separate
  ASGI/Redis deployment architecture is not justified by this commit alone.

## Result and status

Four behavioral candidates received patch-level inspection; the other six
entries were screened by subject or change summary. No product patch was
selected in this pass. The actor-refresh call path and the local account-status
query plan remain explicit follow-ups, so this does not close NeoDB's full
latest-head lane. No tests, build, deployment, or live-service operation was
performed.

Primary sources:

- [NeoDB development guide](https://neodb.net/development/)
- [NeoDB current head](https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b)
- [Recommendation source filter](https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b)
- [Malformed episode cursor](https://github.com/neodb-social/neodb/commit/46d9c4251f98cd04ccf616518190903d54bcae9f)
- [Signed actor refresh](https://github.com/neodb-social/neodb/commit/a945c3fa09b6a69e20daceb345d2de36700987b0)
- [Post author/id index](https://github.com/neodb-social/neodb/commit/c47b0fd5939b938470c4aec771f7858776bc84cc)

## Superseding disposition: actor migration refresh

The actor migration-refresh question is closed by the earlier 2026-10-19 source-path receipt: UserRefreshWorker calls User.fetch_by_ap_id, which reaches ActivityPub.make_user_from_ap_id and the bounded signed-fetch path; sign_object_fetches defaults to enabled. Withdraw the later wording that this call path was unproven. No source fix is indicated for this item. The separate database query/index comparison remains open only if a measured query plan demonstrates a gap.
