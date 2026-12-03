# Upstream Matrix Patch Review, 2026-10-19, Batch 43

This batch screened recent commit metadata for Wanderer, Flohmarkt, Takahē,
and snac2, then patch-reviewed the commits listed below. No runtime source
change was justified by this batch; the comparable behavior is already present
or the upstream change depends on a different architecture.

## Wanderer

- Observed current head `298d3369354862d96bd1f769880a047ca90e2b2e`
  (2026-10-17).
- Reviewed `0f29311ce049079284965f72432aaf3b25ff08b7`, which preserves
  one-element ActivityPub attachment arrays on output and accepts a bare
  attachment object on input. Unfathomably already normalizes singleton
  attachment maps to bounded lists in the inbound ActivityPub path; existing
  tests cover singleton attachments and attachment limits. No change needed.
- Reviewed `319a6d4151227d33616dfeec50145661d713c922`, which logs verified
  inbox processing failures and distinguishes notification-email failure
  after applying an activity. Its handler keeps the successful HTTP
  acknowledgement. Unfathomably queues inbox work asynchronously and preserves
  retry/error classification; copying that acknowledgement behavior would
  conflate queue acceptance with applied activity. Existing request context and
  validation diagnostics are retained. The remote notification-email failure
  path does not exist in the same synchronous form here.
- Reviewed `298d3369354862d96bd1f769880a047ca90e2b2e`, which removes a
  month-based notification filter. Unfathomably's notification queries do not
  impose a calendar-month cutoff.

## Flohmarkt

- Observed current head `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`
  (2026-09-10); screened the 15 most recent commit entries.
- Reviewed `66d6025ecfdc92292cfd31e486185fee9087241c`, which uses the updated
  item when constructing a marketplace-message notification after editing.
  This is the same important stale-state lesson already applied in Batch 42:
  administrator webhook workers load the committed object by ID before
  rendering it.
- Reviewed `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`, which always renders
  the tag-cloud element so an initially tagless listing can receive its first
  tag. This is a template-specific DOM dependency; no equivalent missing
  interaction target was found in the current Worlds authoring paths.
- Reviewed `b220bf67c5638a5fb02a739ad11f5d133749c686` (clarify owner-name
  visibility during setup) and `33c5ea3b368d2c22d7de24ac3b4b8f11a3686fc5`
  (allow an instance to omit its rules section). Both are specific to
  Flohmarkt's site configuration and presentation.

## Takahē

- Current repository head is `d45f22c9c2f5e4feec9f9692c36b8385d51ec981`
  (2024-08-28); the latest 15-commit history contains no later development.
- Reviewed the head's Windows-specific Python dependency marker, which is not
  relevant to this Elixir service.
- Reviewed `8f17b8191277fd4330a897a0166e7a87c97e62d2`, the announcement-edit
  success redirect, and `f86f3a49e4185b37db0cffa3be9458f6279537ec`, safe
  handling for a missing report content field. Unfathomably already has
  announcement changeset/error handling and nil-safe report rendering.
- Reviewed `72eb6a6271d722a8e06bf2f916c62f72f333c3be`, which adds
  `application/activity+json` alongside the JSON-LD media type in signed GET
  requests. Unfathomably already advertises both media types in its outbound
  ActivityPub Accept configuration.

## snac2

- Observed current head `0c4f33b24c41fe38a5fb8ace5f72faac36577590`
  (2026-10-17); the latest released version in this history is 2.96.
- Patch-reviewed `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` (self-quote),
  `49c0e102337bf18c79c152ad20902586ab4005b9` (C `fseek` argument order),
  `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` (poll choice numeric parsing),
  `eada63b66f00a376424c2ff55918e028d5c870ec` (purge old incomplete token
  files), `8c0e4bc69c0481e838e0d8bf515445ff30fa6093` (keep cached RSS files
  outside the public history path), `73acbb1fde7dd36a5a0e0d219dfd05e93708b23b`
  (cache timeline RSS), `1bf6965b0e07d8a8b957fe95630c5f6fdeb66fc0`
  (include termination signal in shutdown log), and
  `461eb10b9bc05caaecc9f1db7ca69eb695c50a09` (remove the notification email
  setting correctly).
- The 2.95/2.96 release notes also describe a notification-page hang on
  oversized filesystem records, notification paging corrections, explicit DM
  mentions, empty EmojiReact handling, and Mastodon API compatibility fixes.
- Relevant equivalents already exist: OAuth cleanup workers remove expired
  tokens and used/expired grants; inbound ActivityPub normalization rejects or
  normalizes malformed reaction data; the Mastodon API is database-backed and
  paginated rather than reading an unbounded notification file; and outbound
  ActivityPub content negotiation includes both supported JSON media types.
- The file-backed RSS cache and on-disk token cleanup do not map directly to
  Unfathomably's database-backed feeds and OAuth token tables. Adding a second
  RSS cache without a measured query bottleneck and privacy-aware invalidation
  would create unnecessary stale-data and visibility risk. The C `fseek` fix
  is language-specific. No direct source change was selected.

## Scope and qualification

- This batch patch-reviewed 19 named upstream commits across four matrix
  sources. It is not a full review of every commit in the global matrix.
- No BE/FE changelog or runtime source changed in this batch; the Batch 42 BE
  webhook work remains separately unqualified for runtime tests on this Windows
  host because native `:majic` setup fails before assertions.
- No production node was changed. Continue with the remaining unreviewed
  matrix sources and commits.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH43.md -->

## Evidence correction

- The focused local lookup confirms grouped notifications use Pagination.fetch_paginated/2; this does not alone prove that the underlying query has no month-based cutoff. The earlier month-cutoff disposition is therefore narrowed to unverified, not an established local equivalent. No source change is selected from that comparison.
- Empty EmojiReact content is explicitly required and validated; accepted reaction names are also bounded by character and UTF-8 byte limits.
