# Upstream matrix review delta: 2026-10-21

## Scope

Reviewed four exact Mastodon commits from the rolling window 2026-10-14
03:48:02 UTC through 2026-10-21 03:48:02 UTC. The upstream API returned 110
commits for that window.

## Dispositions

| Commit | Finding | Disposition |
| --- | --- | --- |
| `4c724894e4e3ca89d0ab0eb54edc97b95297654e` | Mastodon added RFC 9421 ML-DSA-44 verification. | Already covered by `lib/pleroma/keys.ex`, `lib/pleroma/http/message_signatures.ex`, and `lib/pleroma/web/activity_pub/data_integrity_proof.ex`. Existing tests cover delegated assertion keys, algorithm binding, signature-size limits, and cryptographic verification when the OTP runtime supports ML-DSA-44. No duplicate implementation needed. |
| `ee95264639c27a2476edbcb05ee3acee3ffab26f` | Mastodon corrected the condition that renders non-empty status search results. | Already covered by `src/features/compose/components/search-results.tsx`; `search-results.test.tsx` asserts a non-empty result is rendered. |
| `0d10e7b3d956e391d4e40e1ae0ef265152ccca85` | Mastodon treats legacy IME key code 229 as composition in its autosuggest key handler. | No direct port. Unfathomably's composer uses Lexical rather than Mastodon's DOM autosuggest hook. The commit does not establish a defect in the local editor; avoid adding a legacy key-code workaround without a local reproduction. |
| `5204e8ab940f870dbf13863ee92c48febfc4eedb` | Mastodon made attachment metadata optional and guarded media rendering. | Already covered at the wire boundary: `src/schemas/attachment.ts` normalizes absent or invalid metadata to an object, and `src/schemas/attachment.test.ts` exercises missing and explicit `null` metadata. Existing media render paths also use optional access where metadata is optional. |

## Updated counts

- The rolling Mastodon window remains 110 commits.
- The prior exact-disposition count was 34. This delta adds four exact SHAs,
  bringing the count to 38 of 110; 72 do not yet have a dedicated exact-SHA
  disposition in the reviewed receipts.
- The 72 are receipt-unmatched, not proven unreviewed or actionable.
- The canonical matrix window contains 1,412 unique repository/SHA identities
  across 33 projects, with no blank dispositions or conflicting labels. Literal
  suffix counts are 806 explicit closed, 96 open, 271 pending, 0 partial, and
  239 other. Therefore 606 entries are not explicitly closed, but the `other`
  labels must be classified before calling those entries complete or actionable.
- The previously quoted 1,206/206 review estimate is a separate audit measure,
  not the same as the explicit status-suffix counts. Its definition needs
  reconciliation before it is used as the total remaining workload.
- The SHA reference index has 221 rows, but only 11 contain repository
  identity, 29 lack a review-document reference, and only 8 join exactly to the
  1,412-row window. The other 1,404 window identities lack an exact index
  match. That is a coverage/reconciliation gap, not proof those commits were
  never reviewed.
- The matrix has 52 behavior lanes, 51 backed by code and one behavior-only
  FediGroups lane. The exact join between current source heads and review
  receipts remains a separate reconciliation task.

Three commits were already covered or did not transfer directly. Inspecting the
fourth found a remaining defense-in-depth edge in the FE media lightbox: its
dimension lookup could apply the `in` operator to null metadata on an internal
or legacy attachment path. The FE now guards for a non-null object and has a
regression test; the focused contract suite passed all 6 tests. The FE
Unreleased changelog records this behavior change.

The BookWyrm seven-day window returned 40 commits. Its status-delete redirect
commit (`7087253552116a2588020becd5b3bc1fb3ad2161`) matches an existing FE
Unreleased changelog entry describing return to the book, author-profile
fallback, and restoration of the post route on failure. The implementation
source was not inspected in this pass, so this remains a changelog-backed
candidate pending source confirmation, not a fully verified match.

## NeoDB and WordPress ActivityPub

- NeoDB's seven-day query returned 5 commits. Commit
  `7c834971285b2cd243ae68ef6ccda018e267289b` adds source-filtered personal
  recommendations and a paginated dismissed-items API. The local NeoDB
  discovery already supports `all` and `following`, verifies that a response
  explicitly supports `following`, and stores dismissed activity IDs in the
  user's private Worlds settings with a restore view. NeoDB's personalized
  `self` recommendations are a different server-owned ranking source and were
  not approximated using the local received-activity cache.
- WordPress ActivityPub's seven-day query returned 19 commits. Commit
  `aa65a64a683a4b97899fdf110d9d92d7ab16f099` rejects unusable remote media
  URLs and distinguishes displayable media from documents. The FE attachment
  boundary now requires absolute HTTP(S) URLs without embedded credentials and
  drops invalid preview/fallback URLs. The attachment-schema and media-modal
  suites passed: 25 tests across 2 files.
- WordPress ActivityPub commit
  `64be4face5610b4535f4eb38fe0536779af85182` removes replies to remote posts
  from WordPress comment feeds and widgets. That is site-comment ownership
  behavior, not a social timeline rule, so it was not ported.

These are scoped findings only. The reported counts cover six GitHub project
windows so far (Mastodon, BookWyrm, Bonfire, Manyfold, NeoDB, and WordPress
ActivityPub); their 289 returned commit entries are not the full matrix total.
The non-GitHub sources and remaining matrix projects still need their own
bounded, exact-identity windows and dispositions.

## Latest-head reconciliation and image-resource follow-up (2026-10-21)

- Iceshrimp.NET `dev` head `6ec06d40161368f358826e81621e5398a87aa09f` changes
  the final Alpine image to install `ca-certificates`. Exact parent/head
  `Dockerfile` contents were compared; the canonical BE Dockerfile already
  installs `ca-certificates` in its Ubuntu runtime stage, so no code change is
  needed for this commit.
- Iceshrimp-JS `dev` head `1aac2e5b620e188ee86ed1d090a390f55b06c82c` is the
  v2026.5.4 release commit. Its official release notes include security
  hardening and a dimension-plus-megapixel image bound. The patch and compare
  URLs return Forgejo sign-in HTML, so the exact commit diff remains unreviewed;
  the release notes are evidence for the lesson, not a substitute for its code
  patch.
- Applied the image-bound lesson to the existing isolated blurhash driver:
  metadata decoding now skips thumbnail/blurhash work above 16,384 pixels per
  axis or 40 megapixels, while retaining the original upload and extracted
  dimensions. A 40 MP RGBA plane is about 153 MiB, below the driver's 256 MiB
  ImageMagick memory budget with room for conversion overhead.
- Focused Python tests: 2/2 passed. The whole driver file ran 8/10 on Windows;
  the two existing failures require POSIX `resource` and symlink-creation
  privilege. BE Mix integration tests remain unqualified because Windows
  lacks the POSIX headers required by `majic`.
- Reconciled current-head patch count: 49/50 reviewed, with Iceshrimp-JS as the
  sole inaccessible exact diff. The separate Mastodon 2026-10-14..21 window is
  110 commits, 38 exact-SHA dispositions, 72 receipt-unmatched. Do not merge
  this with the older 122-observed/103-ledger snapshot or the 50-head count.
- No FE change or server deployment was made in this batch.
## Follow-up patch reviews (2026-10-21)

- NodeBB `740511c` ([source](https://github.com/NodeBB/NodeBB/commit/740511c)) accepts ActivityPub `tag` as either an object or an array when extracting title emoji. The BE's existing ActivityPub emoji normalization and single-object regression coverage already address this shape; no duplicate patch selected.
- NodeBB `387099d` ([source](https://github.com/NodeBB/NodeBB/commit/387099d)) URL-encodes a moderation target ID in NodeBB's flags-detail template. This is a NodeBB admin-route concern without an equivalent Unfathomably route; no port selected.
- These exact patch reviews are recorded separately and do not increment the current-head denominator until the repository/full-SHA crosswalk is reconciled.
- The WebFinger comparison in this batch exposed a BE contract defect: non-2xx responses could be returned as `{:ok, response}` and the failure logger could dump the body. Canonical BE now returns a typed HTTP-status error and logs only bounded diagnostic information; the regression test and changelog are in the canonical BE tree. Focused formatter passed; ExUnit remains unrun due the known Windows native dependency blocker.

## 2026-10-21 continuation: Lemmy, Castling.club, NeoDB

- Lemmy `f4ad406226c27ed16bcd98c9b6408934c9f00f00`: per-community vote settings are already covered by canonical BE/FE. BE stores four policy modes, authorizes group-manager updates, maps ActivityPub Group fields, and enforces incoming/local votes; FE controls and regression tests exist. No duplicate port.
- Lemmy `fc640cf86a130bc897d83dbd06d84c3c7d9b16e3`: Rust/Extism toolchain, dependency, and Clippy updates only; no protocol behavior to transplant.
- Castling.club `9425d14be5c78941fbb4d5efecda6ee4dff34eb9`: dependency/toolchain refresh and npm minimum-age gate. FE already has equivalent Yarn 4.18.1 `npmMinimalAgeGate: "1w"`; no additional config added.
- NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b`: recommendation source filters and dismissed-item API. FE already provides `all`/`following` filters and persistent bounded per-user dismiss/restore; no NeoDB-specific recommendation API copied into the BE cache.
- This batch adds four exact patch dispositions and closes the NeoDB local product-fit comparison. It does not alter the global current-head denominator pending the exact repository/SHA receipt join. No product code, changelog, tests, builds, synchronization, or deployment changed.
- Remaining independent queues: last reconciled scoped current heads 21/50 reviewed, 29 open; two local comparisons (Fedify auth/context and Ghost Delete cleanup); BE candidate qualification on a supported Linux runner; 1,412 historical rows with incomplete receipt join; Mastodon weekly/2025 and Native API/UI stale candidate queues. Counts overlap and are not additive.
## 2026-10-21 correction and quantified backlog

- This pass reviewed six additional exact upstream patches across Lemmy, Castling.club, NeoDB, Hubzilla, and Fedify. Four were already covered or had no portable behavior to port; Hubzilla required no source change. NeoDB's discovery comparison is closed at the product level.
- Fedify `756933d07ed00530bfadf73e176563dcdeb4a7ed` was reviewed against the local inbox and signature-verification paths. The supported actorless FeatureRequest flow uses verified HTTP-signature identity, same-origin activity IDs, and authoritative collection ownership checks; proof-only or relayed actorless requests remain unsupported pending a distinct principal-authentication design. Fedify's context snapshot is not directly applicable to the local JCS Data Integrity Proof path, which does not dereference remote JSON-LD contexts. No runtime change is justified by this comparison. A separate signature-versus-declared-actor fallback question remains a follow-up, not an open disposition for this commit.
- The last reconciled current-head scope remains 21/50 reviewed and 29 open. Do not advance this numerator until the exact repository/full-SHA crosswalk is reconciled.
- The historical window has 1,412 repo/SHA rows: 8 have only a partial-SHA join and 1,404 remain unjoined. These are reconciliation counts, not proof that all 1,404 are unreviewed.
- The Mastodon recent-week query found 122 commits against 103 ledger rows; the exact unmatched-SHA count remains unknown. The 2025 Mastodon ledger still marks 113/119 open in the stale snapshot. The native API/UI inventory has 206 stale candidates, not confirmed defects.
- These queues overlap and must not be summed. The Fedify and Ghost product-fit comparisons are closed as no-port findings: Fedify's supported signed actorless path is already narrowly validated, while its proof-only path needs a separate authenticated-principal design; Ghost's caught post-deletion failure is already sanitized by the local admin fallback. The generic signature-versus-declared-actor fallback question remains a separate security follow-up.
- No backend/frontend source, tests, build, or deployment changed in this pass. Owncast was not reopened.

## BookWyrm status-delete source confirmation (2026-10-21)

- Upstream `7087253552116a2588020becd5b3bc1fb3ad2161` loads the concrete
  status subtype before deletion and avoids redirecting back to the deleted
  status when its referer is that status page. It redirects to the associated
  book, or to the author's profile when the status has no book.
- The Django `select_subclasses()` detail has no direct Ecto equivalent. The
  user-visible navigation behavior is already implemented in the canonical
  FE: status-detail deletion leaves for the native activity resolution path
  (the linked book when present), otherwise the author's profile, and restores
  the deleted route if the request fails. The native book-resolution test and
  status-action fallback/restore test cover these paths.
- Source was inspected; tests were not rerun in this review. No duplicate
  source patch or changelog entry is needed.
- Primary source:
  https://github.com/bookwyrm-social/bookwyrm/commit/7087253552116a2588020becd5b3bc1fb3ad2161

## Misskey 2026-09/10 security and interoperability pass
- Reviewed the Misskey 2026.9.0 security advisories and the 2026.10.0/2026.10.1-alpha release notes for directly transferable risks; this is a scoped patch review, not a claim that every post-release Misskey commit is complete.
- The custom-emoji archive path-traversal and archive-file-read findings map to local emoji pack import. The importer routes extraction through Pleroma.SafeZip; its preflight checks portable relative paths, symlink traversal, entry count, per-file size, and total expanded size. Existing SafeZip regression tests cover traversal and resource limits, so no production extraction change was justified.
- Restricted interaction metadata is guarded by Visibility.visible_for_user? in ActivityPub reaction collections, Mastodon favourite/reblog account endpoints, and the Pleroma reaction API. Added an anonymous-request regression case for a follower-only object's emojiReactions collection.
- Misskey's HTTP Signature request-target query fix is already reflected in local outbound ActivityPub publisher, object-fetch, follower-sync, and block-sync signing. The receiver's legacy path-only signature fallback remains for compatibility and was not changed without a demonstrated authorization bypass.
- The libheif/sharp advisory does not map to a direct BE Hex dependency in the current lockfile search. System image-codec exposure is deployment-level and was not established by this source review.
- No resolved-head or predecessor-patch join count was changed by this pass; current audit counts remain 53 resolved refs across 52 projects and 26 predecessor patch joins to reconcile.
- Misskey GHSA-xc6c-m4f7-jcc9 also motivated a local defense-in-depth fix: digest email post content used the site-configurable HTML scrubber before being marked safe for email output. Added a dedicated email sanitizer pinned to Pleroma.HTML.Scrubber.Default and a regression test with an empty/permissive instance markup policy; other email fields remain ordinary escaped template output.
