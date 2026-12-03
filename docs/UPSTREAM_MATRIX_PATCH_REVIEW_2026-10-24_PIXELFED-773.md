# Pixelfed historical matrix row 773 review

## Source

- Repository: `pixelfed/pixelfed`
- Merge commit: `a4b4fb3a583c4de5f603fa03092d580336d208c3`
- Subject: `Merge pull request #7451 from pixelfed/staging`
- Official PR diff: 305 paths. This is a broad staging merge, not one
  independently portable feature patch.

## Disposition

- Secure-media redirect origin normalization is already covered by
  `Pleroma.HTTP.RedirectCredentials`: origins include normalized scheme, host,
  and port; DNS names are lowercased, trailing dots removed, and IDNs encoded
  before comparison. Origin-bound credentials are stripped on cross-origin
  redirects. No duplicate port was made.
- NodeInfo failure cooldown is already separate from delivery health. Instance
  metadata refreshes are coalesced, cache failed probes, and merge metadata
  without overwriting a newer reachability snapshot. No migration was made.
- Hashtag creation already uses conflict-safe insertion in `Pleroma.Hashtag`,
  rather than a read-then-create lock sequence. No duplicate race fix was
  needed.
- Reply counts already use atomic JSONB updates and clamp decrements at zero.
  Account deletion already streams bounded batches ordered by ID, avoiding
  OFFSET paging over a shrinking set. No counter or deletion port was made.
- Pixelfed's approved-quote retry behavior is not copied: its patch changes
  which requester receives an Accept for an existing host-bound stamp, while
  Unfathomably's quote authorization binds approval to an actor. Relaxing that
  binding without equivalent actor-level proof would weaken consent.
- Pixelfed's custom-emoji importer validates an ActivityPub document ID against
  its fetch URL. Unfathomably's allowlisted emoji worker fetches image bytes,
  never uses a remote document ID as the cache key, refuses to replace an
  installed shortcode, and applies URL, size, and path checks. The patch is
  not directly applicable to that different import flow.

## Privacy follow-ups kept open

## Media migration disposition

- Pixelfed found that `original_sha256` can describe pre-optimization upload
  bytes, while the object being migrated is the optimized file. Comparing those
  values rejects valid migrations. Its replacement verifier checks destination
  existence and size, but equal size is not proof of byte integrity, so that
  weaker check is not copied.
- Unfathomably's HA contract explicitly leaves media replication to the
  deployment layer; there is no corresponding BE media-migration routine to
  patch here. Any future copy-and-prune workflow should hash the current source
  bytes and compare them with the destination bytes, verifying thumbnails
  separately before deleting either local copy.

- Pixelfed added a regression test for private posts escaping from a
  pinned-only profile query. This review did not establish the equivalent
  Unfathomably endpoint's exact per-viewer filter, so this is not marked as
  locally proven safe or as a reproduced defect.
- Pixelfed protects an administrator's sensitive-content decision from a
  later remote `sensitive: false` update. Unfathomably records admin scope
  changes as `status_update` moderation-log entries, while remote updates pass
  through the ActivityPub object-update path. A safe implementation needs to
  preserve an explicit local override without preventing the remote author from
  removing their own warning when no override exists. This requires a focused
  regression test and a local override representation; the Pixelfed
  morph-column workaround is not transplanted blindly.

## Qualification

- Reviewed selected behavior-bearing patches and tests for status/hashtag
  pipelines, deletion, media-fetch redirects, NodeInfo isolation, quote
  approvals, and the NSFW/pinned-privacy cases.
- No Pixelfed or Unfathomably tests were run in this review pass.
- No runtime source change or deployment was made. The two privacy follow-ups
  above remain open; this row must not be represented as fully closed until
  they are resolved or explicitly dispositioned against the current local
  implementation.
