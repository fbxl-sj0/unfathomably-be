pstream Matrix Audit Status - 2026-10-20

This checkpoint records the remaining audit scope and a source change made
while advancing it. Counts below are the latest reconciled snapshot, not a
claim that later receipts have been deduplicated into a current completion
total.

## Remaining work

- Federation matrix: 52 behavior lanes, 51 source-backed. The last fully
  reconciled source-lane snapshot had 4 complete and 47 incomplete; newer
  receipts exist but have not been deduplicated, so the current unique count
  completed is unknown.
- Source-head refresh: the latest checkpoint records 32 of 51 active source
  heads refreshed and 19 still to refresh. This is not patch-review progress;
  the unique head and patch-review numerators remain unreconciled across
  overlapping receipts.
- Mastodon, 2026-10-13 through 2026-10-20: 103 commits, 6 fully dispositioned,
  1 partial, 96 untouched (97 open review units).
- Mastodon 2025 screen: 119 subjects, 6 patch-reviewed, 113 open; the full
  corpus denominator and cursor remain unknown.
- Cross-project 2026-09-22 through 2026-09-30: 1,412 commits across 33 streams;
  per-commit dispositions are not yet counted.
- PeerTube seven-day slice: all 32 rows dispositioned, comprising 19
  substantive commits and 13 translation-only commits screened separately.

## Material change in this pass

Iceshrimp.NET commit `4457e0a2bb929e51eaca9b2687659ccc19fc4875` enables
linear-light image shrinking in libvips while leaving blurhash resizing
unchanged. The BE now applies the equivalent ImageMagick colorspace sequence
to the opt-in media-preview proxy: linear RGB before resize, then sRGB before
encoding. Normal uploads are outside this path, and the preview proxy remains
disabled by default.

This is a source implementation, not merely a compatibility note. No test,
build, or deployment was run in this batch.

## Reconciliation update, 2026-10-20

- The Mastodon moderation-subscription commit's partial review is now fully
  dispositioned as no-port after review of the commit and current upstream
  service code. Its seven-day ledger is 8 fully dispositioned, 0 partial, and
  95 untouched (95 open out of 103).
 - Gancio, Mitra, and Forgejo current-head windows have separate completed patch-review records. The remaining head-mapping gap is microblog.pub on SourceHut.
- PeerTube's 32-row seven-day slice is fully dispositioned (19 substantive,
  13 translation-only).
- The overall current-head join remains unreconciled: 50 concrete head results
  are recorded for 51 source-backed repositories, with microblog.pub's
  SourceHut mapping unresolved. The 1,412-row historical corpus still has no
  trustworthy deduplicated reviewed/remaining count.
- No runtime source was changed and no qualification or deployment is claimed
  by this reconciliation.

## Forgejo current-head update, 2026-10-20

The official Codeberg API was available directly even though the browser
fetcher could not open Codeberg. The Oct 20 head and its 20-commit window have
now been reviewed; see
`UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_FORGEJO_CURRENT_HEAD.md`. This closes
the Forgejo patch-content gap for that window, not the wider 52-lane matrix or
the unreconciled 1,412-row historical corpus. No runtime source was changed.

## BookWyrm Series projection, 2026-10-20

- Implemented cache-only SeriesBook relationship projection for reading
  discovery, validating that each relation points back to the Work that
  referenced it. The FE now opens each Series through the local resolver.
- The Mastodon Oct 13-20 queue remains 8 fully dispositioned and 95 untouched
  of 103. The API/UI revalidation count is a view over the same historical
  window CSV; keep the overlapping scopes non-additive.
- Qualification and deployment remain pending.

### Series workflow source reconciliation

- Current FE source renders the Series collection's `series_books` in the
  published order and links each SeriesBook entry to its associated Work.
  The focused `native-resolved-object-card.test.tsx` run passed 5/5 tests.
- BE source already projects cached SeriesBook membership into reading
  discovery. Added a direct regression for a Work that references a cached
  SeriesBook and Series record. This BE test was not run; the existing Windows
  `majic`/`arpa/inet.h` blocker still prevents claiming BE qualification.
- This corrects the older description of the Series workflow as a missing
  implementation. Runtime qualification and live deployment are still open.
## Mastodon current-week continuation, 2026-10-20

- Patch-reviewed home cursor handling (f65db5bf245d7914f489f9af4336ef01d009f6f6): no port; the BE already has home-timeline regression coverage for since_id and adjacent min_id paging.
- Implemented the Safari/IME key-code 229 repair from 0d10e7b3d956e391d4e40e1ae0ef265152ccca85 in canonical FE, with a lifecycle regression covering Enter, Tab, ArrowUp, and ArrowDown.
- Partially reviewed c9f4bb23ea528f7613adb81356848a22a60af0ea; local composer dirty-state and draft persistence must be reconciled before deciding whether to add a beforeunload warning.
- Mastodon Oct 13-20 now stands at 10 fully dispositioned, 1 partial, and 92 untouched of 103. The standalone review is UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MASTODON_IME.md.
- FE test not run; no build or deployment. This update supersedes earlier same-day Mastodon counts.
## Current open-work counts (2026-10-20; queues overlap)
- Federation behavior matrix: 52 lanes, 51 source-backed. Current-head source joins: 50/51; one SourceHut source/head mapping remains unresolved.
- Mastodon Oct 13-20: 12/103 fully dispositioned, 1 partial, 90 untouched (91 not yet closed).
- Mastodon 2025: 6/119 patch-reviewed, 113 open.
- Historical matrix: 1,412 ledger rows; unique commit-SHA denominator is not reconciled, so no overall percent or additive remaining total is claimed.
- API/UI revalidation view of the same 1,412-row `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`: 1,206 dispositioned, 206 open/revalidate; it overlaps the platform commit queues and is not additive.
- Closed scoped lanes remain closed: PeerTube 32/32 for its 7-day pass; Gancio and Mitra current-head reviews; Forgejo official Oct 20 window (20 commits).
- Next: finish the 90 untouched Mastodon commits and resolve the i18n partial; reconcile the historical unique-SHA denominator and the one current-head source mapping.
## 2026-10-20 continuation: recent upstream slice

Reviewed 16 recent commits across Mastodon, BookWyrm, WordPress ActivityPub, Lemmy, and GoToSocial. Disposition: 12 closed by existing behavior or no matching product surface, 2 partial implementation candidates, and 2 local-evidence checks still open. This is a review slice, not 16 source changes.

Mastodon:
- 77f42b61dbdc35b9ed4c621f4b729202fddca6ed: Mongolian vertical writing support is implemented in the FE and has regression coverage; qualification remains pending.
- 684b0f574c85ff855bc728ecbb4b90ade468b0b6: density preference removal/default spacing is not applicable; the FE has no corresponding density preference.
- 16524aaba202d60c63419d81175ab4a9cf30ac0e: the v2 admin-report notification translation surface has no local equivalent; close as not applicable.
- Seven-day window: 14/103 fully dispositioned, 89 not yet reviewed. Separate 2025 window remains 6/119, 113 not yet reviewed.

BookWyrm:
- 167fbe0c5814dbfd64ebba8c236ddaa6bb32a931: actorless shared Series handling is already covered by a BE regression test.
- fad15e4baccadc44582d13c6042fbdfb4499e452: missing-edition suggestion hardening has no matching suggestion-list surface; current preferred-edition fallback is safe.
- 67adbe9d5a98f271975753a6f38fdc6624cda7bb: last-editor metadata is already projected and shown in the FE with coverage.
- All three commits are dispositioned; no additional patch indicated.

WordPress ActivityPub:
- 64be4face5610b4535f4eb38fe0536779af85182: WordPress reader-comment feed behavior has no matching local feed surface; close as not applicable.
- aa65a64a683a4b97899fdf110d9d92d7ab16f099: closed as already covered after source comparison. `Transmogrifier.fix_attachments/1` accepts singleton and list forms, bounds remote candidates before per-item mapping, validates HTTP(S) URLs, and normalizes media fields; existing regression cases cover singleton maps, video MIME types, and malformed entries. The WordPress image-block insertion path is not our rendering model, so no patch was selected. Tests were not run in this review.
- dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1: closed as not applicable. WordPress generates federated summaries from Gutenberg blocks and its `<!--more-->` marker; this server forwards object `content` and `summary` rather than generating CMS excerpts. No equivalent behavior to port.

Lemmy:
- 0067b6059ef9de5fcbb40fdc2ba33963b238994d: liked/saved comment exclusion is Lemmy's combined post/comment schema concern; no direct local port.
- 75c14a94fe4aaad58d534491ab488b983b49f48b: private RSS cache behavior remains open until the local RSS route/auth/cache boundary is confirmed. Do not infer equivalence from generic cache headers.

GoToSocial:
- d02dc1533a89aa71aed9235ececfc6676795693f: defensive JSON parsing in the admin AP-URL debug UI has no matching local UI surface.
- fad24a7789c516eb4831c7465eb03839f8d94e3a: empty-mentions diagnostics are observability-only, with no protocol behavior to port.
- 0be6d0eb85fae22c2d8f1e078849c02fe0fa0e47: instance Let's Encrypt registration belongs to deployment/proxy configuration, not the application federation layer.
- 15c856abd268c66dca2ba2d12d5d6d197436f66d: the pre-2FA session authorization distinction is already enforced by local MFA and registration-binding checks.
- 49d891062d746a17654f364b3b914b72bd393104: the search overhaul has a real partial gap. Local search already supports several content operators and Meilisearch/DB backends, but GoToSocial's richer source/date/relationship operators are not yet accounted for. Keep open as a product-level search candidate; do not treat an FTS backend replacement as required.

Carry-forward denominators (overlapping ledgers; do not sum):
- Behavior matrix: 52 lanes; 51 have source-backed rows; 50 current-source joins; one SourceHut mapping remains unresolved.
- Mastodon 7-day window: 14/103 dispositioned; 89 open.
- Mastodon 2025 window: 6/119 dispositioned; 113 open.
- Historical upstream ledger: 1,412 rows; unique-SHA denominator is unresolved, so no honest commit-level completion percentage yet.
- API/UI audit view of the same 1,412-row `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`: 1,206 rows dispositioned; 206 open or requiring revalidation. This view overlaps the historical commit queues.
- PeerTube 32/32 is closed; Gancio/Mitra current-head reviews and Forgejo's Oct 20 window of 20 commits are closed.
### Disposition correction after validator source inspection

The validator's `fix_url/1` accepts a string in an attachment object's `url`
field, plus compact URL maps, `href` forms, and bounded URL arrays. It does not
normalize a bare string used as the attachment object itself. WordPress
ActivityPub commit `aa65a64a683d8aa3ac76a7dcadc1b406ad08b76` covers that distinct
wire shape. The BE now wraps a bare string as a generic `Document` URL and lets
the existing validator enforce HTTP(S)-only URLs and bounds. This preserves a
safe link, but does not infer image, video, or audio MIME types; media-specific
preview equivalence remains open. Regression coverage was added for HTTPS and
rejection of `javascript:` URLs; qualification is pending.

Updated disposition for the 16-commit slice: 13 closed, 1 partial source candidate (GoToSocial-style search operators), and 2 narrow evidence checks (WordPress summary/more-marker behavior and Lemmy private-RSS caching).
- The GoToSocial search commit `49d891062d746a17654f364b3b914b72bd393104`
  has now yielded a safe locality subset: `is:local` and `is:remote` filter the
  existing Activity origin flag. Its larger FTS backend architecture and other
  operators remain separate open work; the focused database test is added but
  has not been run.
## Pixelfed current release follow-up: Like identity

Pixelfed PR #7709 (merged Oct 2026, release 0.15.0) changes both Like and Undo(Like) to use status.object_url when present, falling back to the human status URL. This matters when the ActivityPub object ID differs from the web-facing permalink. Local Builder.like delegates to object_action, so the exact emitted object value and the stored Undo payload still need a focused comparison. Do not assume the call path proves canonical-ID behavior. This is the next Pixelfed check, not yet a confirmed local defect or patch.

Pixelfed 0.15.0 also lists FEP-044f consent-respecting quote posts and FEP-8fcf followers collection synchronization; check these against the current outbound quote/follow-collection implementations as part of the same current-release slice.
### Pixelfed PR #7709 implementation

Applied a BE guard in Builder.like: when the stored object has a binary ActivityPub id, the outgoing Like explicitly uses it as object instead of inheriting a potentially different human permalink from the shared object-action path. The stored Like payload therefore also supplies that canonical reference when serialized inside Undo(Like). No fallback behavior changes when the object has no binary id. Focused tests, lint, build, and deployment remain pending.
## 2026-10-20 current-head follow-up: Pixelfed and Misskey

Pixelfed:
- PR #7709's canonical object ID correction is implemented in Builder.like and recorded in the BE changelog. Qualification is pending.
- The current Pixelfed release's FEP-044f quote-consent flow is already represented by local QuoteAuthorization, QuoteRequest, revocation workers, and lifecycle tests.
- FEP-8fcf is already implemented with the signed Collection-Synchronization header, partial followers endpoint, reconciliation worker, and authentication/integrity coverage.
- PR #7695 nests a fully Mastodon-shaped account object under reblog. This needs a direct comparison with local status rendering before closing; it may already be covered.
- The latest Pixelfed staging merge otherwise contained dependency/configuration/documentation changes, not new federation behavior.

Misskey:
- Current API head on 2026-10-20 is 069d2d40a4. Reviewed the current Move fix PR #18023: it transfers local followers from a moved remote actor to a local Move destination and handles the destination by local database ID because its remote URI is absent.
- Local tests and worker evidence show the existing migration path handles the moving account's own follows and copies local reblog-mute preferences. The reverse direction, local followers of a remote actor moving to a local target, is not established by those tests. Keep this as an open interoperability candidate; implementation must be attached to the authenticated incoming Move path and preserve allow-following-move preferences.
- Misskey PR #13676 rejects per-file sensitive Drive media as profile avatar/banner and adds removal actions. Unfathomably has no durable per-upload sensitivity flag, so that rejection is not safely portable; profile sensitivity is status-level and must not be inferred onto a reused file. The BE already accepts an empty avatar value to clear profile artwork. The FE avatar picker previously ignored the existing `useImageField.onClear` callback; an accessible removal control now connects it to that supported reset path.
- Misskey PR #18013 strips HTML from instance descriptions before using them as link-preview metadata. The applicable local plain-text outputs were NodeInfo and the PWA manifest; both now use the existing content-aware HTML-to-text helper. The Mastodon instance API's intentionally rich description remains unchanged, and focused BE execution is pending.
- The Misskey Move gap is higher priority than the two profile/preview comparisons because it can leave the local social graph attached to the obsolete actor after an otherwise accepted Move.
### Misskey Move transfer: covered by current source and regression test

The earlier conclusion that no inbound Move transfer test existed was stale.
`Transmogrifier.handle_incoming/2` verifies that the origin and target differ
and that the origin appears in the target's `alsoKnownAs`, then delegates to
`ActivityPub.move/3` with `local: false`. That path stores the Move and queues
the existing `move_following` operation. `FollowingRelationship.move_following/2`
limits the transfer to local followers with `allow_following_move == true`.

`test/pleroma/web/activity_pub/transmogrifier_test.exs` has a dedicated test
that checks the queued operation, executes it, verifies the opted-in local
follower moved, and verifies an opted-out follower stayed on the origin.
Misskey PR #18023's database-specific null-URI correction does not apply to
our stable local ActivityPub actor IDs. No source patch is required. The test
was inspected but not run in this review.

## Current-head review corrections - 2026-10-20

- BookWyrm's Oct 19-20 current-head changes were patch-reviewed: Series is a
  shared catalogue object rather than being owned by a user; missing editions
  in suggestion views are BookWyrm-specific and have no matching local
  suggestion-list surface; last-editor metadata is already projected for the
  local Series view. No duplicate code change is indicated.
- WordPress ActivityPub commit `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1`
  now builds a teaser summary before the `<!--more-->` marker while preserving
  the full post body. Locally, ActivityPub summary is exposed as `spoiler_text`
  and the FE keeps it behind the normal reveal control. The wire data does not
  identify whether that summary is a teaser or a content warning, so inferring
  a different presentation would risk exposing intentionally hidden content.
  No behavior change is made.
- GoToSocial search candidate `49d891062d746a17654f364b3b914b72bd393104`
  resolves in the official Codeberg API as a 2026-10-14 commit. The 2026-10-19
  current head is `d02dc1533a89aa71aed9235ececfc6676795693f`, an admin AP-URL
  debug-view JSON error guard with no equivalent local screen. See
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_GOTOSOCIAL_CURRENT_HEAD.md`.
- Current-source mapping is still 50 concrete results of 51 source-backed
  lanes, with one mapping unresolved. Older refresh receipts say 32/51 and
  36/52; these are not reconciled with the newer mapping receipt and must not
  be presented as a single head-refresh count. The 1,412-row historical corpus
  still lacks a deduplicated full-SHA denominator.

## Audit-count correction, 2026-10-20

Earlier progress figures such as 28/52, 32/51, and 36/52 describe conflicting repository-head refresh receipts; none is a trustworthy count of reviewed patches or remaining work. The current source-backed inventory is 50 concrete repository-head joins across 51 source-backed lanes, with one source mapping unresolved. The separate behavior matrix has 52 lanes, including one behavior-only lane. The historical corpus contains 1,412 commit rows across 33 project streams, but it has not been deduplicated by commit SHA or reconciled with patch-level dispositions, so an exact unique-commit remaining count is not yet supportable. Keep these queues separate and do not sum them.

This pass resolves the apparent Misskey Move gap: incoming Move already validates the alias relationship, queues follower migration, honors each follower's opt-in, and has focused regression coverage. BookWyrm's currently checked changes were either already represented locally or had no corresponding safe code path to port. WordPress' teaser-summary change cannot safely be separated from intentional content warnings in the current ActivityPub/Mastodon status shape. The cited GoToSocial SHA remains unmapped and is not counted as reviewed.

## Superseding source-count and candidate correction (2026-10-20)

Supersedes the immediately preceding correction's claim of 50/51 current-source joins. Batch 67 confirms 52 mapped source-repository identities after the Flohmarkt mapping, plus a rejected FediGroups attribution; the behavior matrix is separately 52 lanes (51 repository-backed and one behavior-only). The latest-head refresh numerator is still unreconciled: recorded 36/52, 25/52, and 32/51 figures do not share a demonstrated repository/SHA join. Do not present 50/51 or any refresh percentage as confirmed.

The 1,412-row CSV is only the September 22-30 commit window, across 33 project/repository/branch streams. Unique SHAs and unique open dispositions have not been computed; the exact full-history remaining commit count is unknown.

Additional source dispositions in this pass: Misskey Move is already implemented and covered by a focused test; Pixelfed #7695's nested account is covered by local nested account rendering; Pixelfed #7709's ActivityPub object-ID behavior is already present in the outbound Like builder. No duplicate code change was made. The focused WriteFreely redirect test still cannot reach ExUnit on this Windows host because majic needs POSIX arpa/inet.h; no build toolchain was installed. The FE image-resize recovery patch from the previous pass remains unqualified because Vitest is unavailable locally.

2026-10-20 Mastodon slice evidence: six commit SHAs were diff-reviewed and found covered by current FE search, IME, and attachment-metadata handling. Do not decrement aggregate pending counts until joined against prior receipts by SHA. Two substantive items remain open: Mastodon cd72a2faf88675483f306c6445a13b4a5068f196 needs a local hashtag-query plan comparison; Mastodon ed6f3be007001e3e9b96e63cd0e8c4cef23752cd needs safe ML-DSA-44 RFC 9421 key-resolution support. Local LD proof code already has capability-gated ML-DSA; HTTP Message Signatures remains RSA/Ed25519. Windows focused BE test compilation stopped in majic before ExUnit due missing POSIX arpa/inet.h. No deployment occurred.

## Quantified continuation snapshot - 2026-10-20

This snapshot supersedes earlier, internally inconsistent progress paragraphs for the focused current-head review. It does not merge separate, overlapping audit queues.

- Current source-head patch review: 12 of 51 project heads fully reviewed; 39 remain. This is the bounded current-head queue, not the full historical commit audit.
- Five additional heads dispositioned in the latest pass: GoToSocial `d02dc1533a89aa71aed9235ececfc6676795693f` (admin-only debug UI JSON handling, no local equivalent); Bonfire `cafbb23cffbe4dcbf40a391afff658e312c536a1` (release/localization-only); Manyfold `7a5411e5aa209aa5af19017f48a43edc7bfd5d8c` (CI/image-derivative test changes, no direct runtime port); NIP-01 `0b5532c0355ab27f447e071a93c09cf3a2b4aad5` (empty-selector behavior already enforced and covered); ActivityPods `447325b127c7325b0be1d0a9dbc2783ca0c436e9` (onboarding JPEG optimization gap implemented in FE).
- FE implementation: onboarding now applies the existing 200 KiB optimization target to JPEG avatars only, preserving other image formats. Focused Vitest passed 2/2; focused ESLint exited 0. No full build or deployment was run.
- BE regression coverage: local recipients are excluded from outbound remote-delivery selection even when present in `to`/`cc`/`bcc`. Formatter passed. ExUnit remains unrun because this Windows checkout path contains spaces and the Make wrapper split it into targets; this is a wrapper limitation, not a passing test.
- GoToSocial FTS commit `49d891062d746a17654f364b3b914b72bd393104` was identified as a broad search-engine change spanning Postgres, SQLite, schema/migration, query code, tests, and vendor files. The API response did not provide patch bodies, so the previously noted search-operator candidate remains open; no port is claimed.

Separate queues, not additive:
- Behavior matrix: 52 lanes, 51 source-backed; the last fully reconciled snapshot was 4 complete and 47 incomplete. New receipts still need deduplication.
- Historical commit ledger: 1,412 repository/SHA rows; 1,404 lack an indexed review pointer. This is a pointer-reconciliation count, not a count of unreviewed commits. The unique patch-reviewed/open denominator remains unknown.
- Mastodon 2026-10-13 through 2026-10-20 has 103 items, but saved snapshots conflict; reconcile its per-SHA ledger before reporting a current remaining count.
- Mastodon 2025 has 119 items, with the latest stable ledger snapshot at 6 reviewed and 113 open.
- API/UI revalidation view of the same 1,412-row window CSV: 1,206/1,412 dispositioned and 206 open/revalidate; it overlaps commit queues and must not be added to them.

Next: continue the 39 open current-head reviews, while reconciling historical and Mastodon scopes by stable repository/SHA instead of re-screening already reviewed rows.
## Continuation reconciliation - 2026-10-21

- Current-head review stood at 12/51 in the Oct 20 checkpoint. Two distinct
  full reviews since that checkpoint, Mbin and Takahē, bring the working count
  to 14/51, with 37 heads still needing patch-level review. Diaspora remains a
  partial review. Castling's dependency-age change is a metadata screen, not a
  patch-level review. Reconcile by repository and exact head SHA before using
  this as a release metric.
- The cross-project historical window contains 1,412 rows across 33 streams.
  Its unique-SHA count and unique open-review count remain unknown. The 1,404
  rows lacking exact review-index pointers are not proof of 1,404 unreviewed
  commits. The API/UI revalidation view of the same window CSV records
  1,206/1,412 dispositioned and 206 open or requiring validation; it overlaps
  other queues and is not additive.
- The latest reconciled Mastodon Oct 13-20 slice is 8 fully dispositioned,
  zero partial, and 95 untouched out of 103. The 2025 screen remains 6/119
  patch-reviewed, with 113 open and an incomplete corpus boundary.

## Ledger source clarification - 2026-10-21

`docs/UPSTREAM_MATRIX_WINDOW_2026-10-01.csv` is the underlying 1,412-row
ledger for the 206 open/revalidation count above. There is no separate
206-row candidate file. The raw `_open` and `_pending` suffix buckets are not
the row-level selector for that reconciled count; use each row's repository,
full SHA, disposition and accumulated evidence when revalidating it.

## API/UI row revalidation update - 2026-10-21

- Mastodon commit `6511e595ecf36205a1745965de4563aaea67f9b6` now records two
  current-source FE runs: 9/9 selector tests and 10/10 navigation workflow
  tests. Its disposition is scoped-qualified with release pending. The
  canonical FE release and text changelogs describe the known pending-request
  attention count; production build, browser audit and deployment remain open.
- Discourse commit `49ef283b6d0ffb1c65dabcf70481b65d05b74e5d` remains open:
  the native-078 source manifest no longer matches the current reply-parent
  module and regression file, which now include additional behavior. The old
  80-test receipt does not qualify the current complete source.
- The 206 remains the Oct 20 status snapshot, not a recalculated total from
  this small batch. No count was inferred from terminal-suffix totals.
- microblog.pub's authoritative repository is SourceHut `~tsileo/microblog.pub`;
  its README says GitHub is a mirror. The accessible mirror reports its last
  sync as Oct 10, so repository identity is resolved but the current upstream
  head SHA is not.
- Mastodon commit `ed6f3be007001e3e9b96e63cd0e8c4cef23752cd` was patch-reviewed.
  It adds `ml-dsa-44` key decoding for RFC 9421 HTTP Message Signatures and a
  signed-request regression example. Canonical BE already recognizes that
  algorithm in `Pleroma.HTTP.MessageSignatures` and `Pleroma.Keys`, with local
  signature-verification coverage in `message_signatures_test.exs`. This is
  separate from embedded `mldsa44-jcs-2024` proofs. Disposition: already
  covered; do not add a duplicate implementation. The ExUnit suite was not run
  here, so this is source/test-presence evidence, not runtime qualification.
  Close this exact SHA only; do not decrement a rolling-window count until its
  repository/SHA receipt is joined to that window.
- Lemmy PR #6603's community vote policy is a cross-layer behavior change:
  policy serialization, inbound updates, local vote enforcement, and cleanup
  all matter. Its patch body was not retrievable in this pass; implementation
  remains open rather than being reduced to a cosmetic API field.

Next: continue the 37 current-head reviews by exact repository/head SHA, then
advance the Mastodon seven-day slice and 2025 slice independently. Do not sum
these overlapping scopes or convert missing index pointers into open patches.

## WordPress attachment patch follow-up - 2026-10-20

Official patch reviewed: `Automattic/wordpress-activitypub@aa65a64a683a4b97899fdf110d9d92d7ab16f099`.

The patch accepts string/object/list forms, applies a bounded candidate scan, separates returned media type from the image-only content insertion path, and rejects non-HTTP(S) URLs. Its image extractor defaults missing media types to image unless the ActivityStreams object explicitly says audio/video. The local BE preserves an untyped bare attachment URL as a validated generic Document and applies `Enum.take(@max_remote_attachments)` before per-item mapping. Existing regression cases cover singleton attachment maps, video MIME types, and malformed entries. Do not copy the default-image fallback to arbitrary `attachment` URLs: absent media metadata is not proof that a URL is an image. Disposition: already covered; no source change selected. The tests were not run in this review.

Qualification update: the focused local database-search test was attempted via a temporary `R:` mapping and with Git's `uname` on PATH. This passed the path and platform-detection stages, then failed compiling existing dependency `:majic` because the Windows compiler lacks `arpa/inet.h`. The temporary mapping and PATH change were removed. The test did not run and must not be counted as passed. Avoid further Windows Mix retries; use a Linux test runner when available.

## Misskey sensitive profile media and avatar removal, 2026-10-20

- Misskey PR #13676 (`bfc74465c1de99927cefb34a5b7a3e9dad55c595`) rejects sensitive Drive files as avatar/banner and provides profile artwork removal.
- The backend accepts an empty avatar value to clear artwork, and the profile form already maps a cleared image field to that value. The missing FE avatar removal control is implemented with accessible labeling and a focused interaction test.
- Do not port sensitive-file rejection as-is: uploaded media has no durable per-file sensitivity state in this backend; status-level CW state is not a safe substitute. Adding explicit upload sensitivity needs a separate storage/API design.
- Focused FE verification will be recorded separately. No BE runtime change or live deployment was made.

### Focused FE verification follow-up - 2026-10-20

- `avatar-picker.workflow.test.tsx`: 2/2 passed after the removal control change.
- `native-resolved-object-card.test.tsx`: 5/5 passed for BookWyrm Series entry ordering and local resolver navigation.
- These are focused component tests only. No full FE lint/build/browser audit, BE ExUnit run, or deployment is claimed.

## Misskey instance-description follow-up - 2026-10-20

- Misskey PR #18013 (merge `76820f73954169dbe83d6875c095e2f46b50f476`) converts instance introductions to plain text for link-preview metadata and omits script/style non-content.
- Applied the lesson to Unfathomably's plain-text NodeInfo and PWA manifest fields with the existing content-aware scrubber. Kept the rich HTML Mastodon instance description unchanged. Added a response-level regression for both outputs.
- BE test execution remains pending; no live deployment is claimed.

## Mastodon parameter identity revalidation - 2026-10-21

- Mastodon `0d413257191e343a313c5e74c203bd9a87a1bf2d` is implemented in the BE: selected parameter values are trimmed and lowercased, parameter-only bucket keys are hashed, and these buckets do not depend on forwarded-IP metadata.
- The exact repair was qualified in the October 1 rate-identity artifact: 31 focused tests passed including erratic cases; formatting, warnings-as-errors compilation, and all 70 configured Credo checks on the four touched files passed. Artifact SHA256 `ef42828dedb6f7bf47bb6b5f92c5dea1b2020654ea169f5d29e35bb579ec0b96` deployed to social-b then social-a. The following captcha artifact `15bb8ddbf2257497cca00e5b1893db81537ab844039a1fad4a5e9756bf4a5c16` retained the same `rate_limiter.ex` SHA256 `0e1210567a9ff0f1281736c9874e4c5056923c688d362a2f6c06523fadc86c89`; both nodes passed source parity and readiness checks.
- Current canonical `rate_limiter.ex` has since changed (SHA256 `83EBF869E0FC2DE74D0C779EE9D23158F36254996F0DCA80F1CCAD669397DFA7`); inspection confirms normalization and hashed parameter identities remain. This disposition closes the exact upstream behavior and does not qualify the broader unshipped backend delta or imply distributed HA counters or account-target recovery budgets.
- The matching CSV row is marked `native_parameter_identity_counter_qualified_deployed_closed`. The 206 open/revalidation aggregate remains the last-known summary; no count change is claimed until its exact row selector is joined to this ledger.
## API/UI revalidation count update - 2026-10-21

The prior 206-open snapshot is now reconciled for Mastodon `mastodon/mastodon@0d413257191e343a313c5e74c203bd9a87a1bf2d`. Its exact row carried Native API/UI owner markers `native-api-ui-004` and `native-api-ui-140` and a qualification-pending disposition. The source and release evidence above close that row. Current Native API/UI view: 1,207 dispositioned, 205 open/revalidation, 1,412 total. This update changes only that exact owner; it does not classify the rest of the CSV from suffix counts.
## API/UI row membership correction - 2026-10-21

The previous `1,208 dispositioned / 204 open` note is superseded. The retained `ledger-native-api-ui-3712.csv` is a 1,412-row view with SHA256 `3ed44dece5093f405ca0a1d70b42c7f1c29a3ab7fbdf00637a9dc0ca7416f2c2`; it has an exact 1,412-of-1,412 repository/full-SHA join to the underlying window CSV. In that view the Misskey invitation owner was already closed, so correcting its stale pending disposition in the underlying CSV does not decrement the 206-open snapshot. The Mastodon rate-identity owner was pending and is the one row closed from that snapshot. Current API/UI view is therefore 1,207 dispositioned / 205 open/revalidation / 1,412 total.
### Crosswalk boundary

The retained 3712 CSV is useful for exact historical identity and owner receipts, but it is not a current status mirror: 193 of its disposition values differ from the underlying window CSV. Do not copy its dispositions wholesale or use its old closed rows as current qualification. The underlying window CSV remains the write target; revalidate each owner against its current disposition and accumulated evidence. The 1,207/205 figure above is a one-row update to the last-known API/UI view, not a recomputation from the crosswalk's status suffixes.

## Bonfire linked component revalidation - 2026-10-21

- Revalidated bonfire-networks/bonfire-app@c8397295990e7d114fe381193b26ee87d8387f0c against all 14 component revisions referenced by its generated changelog update. The parent commit itself changes only the generated changelog; the linked revisions cover Bonfire's ACL composer, group destinations and audience controls, group search, composer presentation, and YouTube media canonicalization.
- Native equivalents are already implemented: group reply drafts inherit and reauthorize the stored parent audience; ReplyPolicy enforces reply access; group compose context and quote approval are separate; group lookup uses the local indexed name/handle search. The three core BE files lib/pleroma/web/common_api/activity_draft.ex, lib/pleroma/web/activity_pub/reply_policy.ex, and test/pleroma/web/common_api/group_reply_audience_test.exs still match their deployed native1304 source pins. Local rich-media preview identity does not use rel=canonical, so the Bonfire Files deduplication fix has no direct local target.
- Exact historical receipts native1308/native1285/native1304 record 82 BE cases, 122 FE cases plus strict lint/type/build, protected-reply and quote browser checks, and the BE/FE releases on both social nodes. The text changelogs are now updated. No new test, build, deployment, or live probe was run in this revalidation.
- Current CSV disposition now records native_group_reply_audience_security_qualified_deployed_closed. This exact row was already closed in the historical owner view; the last-known 205 open/revalidation count is unchanged. The separate later inbound GroupPostingPolicy source is not represented by the old release pin and remains outside this row's qualification claim.

## FE changelog-only HA rollout - 2026-10-21

- Deployed the canonical FE dist/changelog.txt as one immutable 1,732-byte artifact. SHA-256: 3306AA05B071BBAA84D8D3DE36599F8F306F0CB2E4F2E47ADCA282E3954338D4; ZIP SHA-256: 8ED4C6ED27EE7CE4AB78EF713C564A0FFBA41D1323F54EE2AF6E9A212AA05717.
- Rolled social-b first, then social-a, using the planned-drain helper. The public health route identified social-a while B was drained, then social-b while A was drained. Both direct /changelog.txt reads and the public read returned HTTP 200 with the same new SHA-256. Both nodes returned to ready with connected_nodes=2; public /healthz is alive.
- Scoped 745-byte pre-update copies were retained at /var/backups/unfathomably/uf-fe-changelog-20261021-215009Z-fe-social-b/changelog.txt and /var/backups/unfathomably/uf-fe-changelog-20261021-215009Z-fe-social-a/changelog.txt; both match the prior SHA-256 69118023D754BA5E066DA778DF42E6E3797831B0774295A7871DFD35FC8EF2AA. Private staging directories were removed. No Pleroma restart occurred.
- pleroma.service returned no error-priority journal entries since the deployment start. This was a static changelog overlay; no FE build or BE application deployment was part of this rollout.
- The API/UI owner view remains at 1,207 dispositioned / 205 open-revalidation / 1,412 total. The static-text rollout closes no additional owner. Full artifact and HTTP receipts are in E:\codex-state\uf-fe-changelog-20261021-215009Z\rollout-receipt.json.
## BE changelog text overlay - 2026-10-21

- Synchronized the canonical BE changelog.txt to /opt/pleroma/changelog.txt on social-b, then social-a. The 29,150-byte file SHA-256 is 85D1F4F3BFDDBFC7408B60A78746176427121E74F540D04FDDB7167A77DA57DE. Both live copies match it and retain pleroma:pleroma ownership with mode 0644.
- Before replacement, both nodes had the same 26,359-byte file with SHA-256 307C5863DD3431161321FDECF87C8AB36054F5228DF811EC931754B28FEF5ECC. Scoped rollback copies are retained at /var/backups/unfathomably/uf-be-changelog-20261021-220411Z-be-social-b/changelog.txt and /var/backups/unfathomably/uf-be-changelog-20261021-220411Z-be-social-a/changelog.txt.
- This was a text-only overlay, applied to one node at a time while each remained ready. No BE code was installed and Pleroma was not restarted. Both nodes returned ready with connected_nodes=2; no error-priority pleroma.service journal entries were returned since the update.
- Private staging directories were removed. The immutable artifact and receipts are in E:\codex-state\uf-be-changelog-20261021-220411Z\.
- The API/UI count remains 1,207 dispositioned / 205 open-revalidation / 1,412 total; syncing this changelog did not close an owner. This is separate from the FE static changelog rollout recorded above.
## Native API/UI snapshot drift - 2026-10-21

- The current write target remains docs/UPSTREAM_MATRIX_WINDOW_2026-10-01.csv (1,412 rows, SHA-256 6F29835148341E28C0FDBC7079FFDA596D7D3D4C41786D3CD76AB85520EB8F43).
- The retained 3712 crosswalk is a historical 1,412-row exact repository/full-SHA join (SHA-256 3ED44DECE5093F405CA0A1D70B42C7F1C29A3AB7FBDF00637A9DC0CA7416F2C2). After the exact Bonfire row update, 192 dispositions differ from the current write target; do not copy its disposition column.
- The latest saved ledger-native-api-ui-3727.csv is a 1,412-row snapshot (actual SHA-256 88707D2862497E88E8584002271A540DBCC4719C10511D1BAD337C6E801568B8), with 200 exact repository/SHA disposition differences from the current write target. Its associated native3727-owner-progress.json claims SHA-256 7d9563389d21bcdedd035683202695ed8af8ad84995a6413048a28efa093be8b and 1,217 dispositioned / 195 open; that claimed hash does not match the file currently present. Treat both as historical evidence, not a current status mirror.
- Therefore the 1,207/205 figure recorded above remains a one-row update to the Oct 20 status view. It is not a completed identity reconciliation or a recomputation from these snapshots. Revalidate exact repository/SHA owners against current source and release evidence before changing more rows.

## Native API/UI FE release identity revalidation - 2026-10-21

- Revalidated `manyfold3d/manyfold@007102543e2a295d9fa4306ad3f5d5d1c5d714ad`. Current FE package and lock resolve Three 0.186.1 with `@types/three` 0.186.0. The dirty `src/components/native-model-viewer.tsx` is SHA256 `53118BA1184DC0E30F214F3890CECBA4132A784D60F19625E23CD61962CDAA11`, different from the native891 browser-qualified source pin `249a62783f98dbbf211c1117a323fb4a20f9ee328d2cbe2e87ba7580f801239b`.
- Canonical `dist/index.html` SHA256 is `1D78497A4DC415A9EF9A0EC45A153C349AD70D6421E01588799332BEFD13C4F9` and selects `packs/index-D5eEBZdT.js` (SHA256 `E43DA902CB3025414E144FCB742767FF6D92EDA43CCDEB39BE7A20A6A04E8576`). At the read-only live check, social-a, social-b, and public root HTML selected `packs/index-DP0zRBYC.js` with the same 5,828-byte SHA256 `04D987588165ED4D2DE05F079B189A9A0F820A3A32058D9518E93CE1DA8E4878`. Both application nodes were ready with `connected_nodes=2`. The older native891 index-D4 entry remains fetchable but is not selected.
- The Manyfold row remains `shared_three_pair_updated_qualification_open`; the exact source/artifact/live identity gap is appended to the underlying window CSV. Historical 3712/3727 owner snapshots mark this identity closed, so this revalidation does not change the last-known 1,207 dispositioned / 205 open view or claim current 206-row membership.
- FE `/changelog.txt` still returns HTTP 200 and the canonical 1,732-byte SHA256 `3306AA05B071BBAA84D8D3DE36599F8F306F0CB2E4F2E47ADCA282E3954338D4` on both nodes and public. The canonical BE changelog remains SHA256 `85D1F4F3BFDDBFC7408B60A78746176427121E74F540D04FDDB7167A77DA57DE`; its live text-only overlay is recorded above. No product build, test, or deployment ran in this revalidation.

## API/UI candidate disposition: Pixelfed NodeInfo cooldown - 2026-10-21

- Revalidated the exact row `pixelfed/pixelfed@85076062473bbb127666f826330781ae14d41abd`, owned by `native-api-ui-010`. The captured upstream diff SHA256 is `a508fb46e099e9cbb7f0f38016927a4821f7f775d8fbe4b303d3ec46169e6658`. The patch separates NodeInfo crawler timeout/cooldown state from ActivityPub delivery backoff.
- The local metadata path already persists its own refresh/negative-cache time in `metadata_updated_at` with 24-hour success and 6-hour failed-probe intervals. It merges software metadata without replacing the current delivery endpoint health. The separate recovery worker falls back to WebFinger for non-2xx, malformed, or oversized NodeInfo responses.
- The existing `native788` ExUnit receipt records 129/129 passing cases, including nine NodeInfo/reachability cases covering concurrent delivery state, private NodeInfo URLs and redirects, and transport handling. Canonical hashes for `instance.ex`, `instance_test.exs`, `reachability_worker.ex`, and `reachability_worker_test.exs` match the `native3385` release manifest. Its B-then-A receipts record 3,380 backend pins and readiness checks on both nodes.
- The CSV row now records `native_nodeinfo_cooldown_isolated_by_metadata_cache_qualified_deployed_closed`. This closes this exact cooldown candidate. It does not disposition broader Retry-After or federation-health policy work.
- The API/UI view moves from the last reconciled `1,207 dispositioned / 205 open-revalidation` to `1,208 / 204 / 1,412`. This is one exact row closure from the 206-owner baseline. The canonical BE and FE changelogs remain synchronized from their prior HA overlays; this already-deployed behavior required no new source, schema, changelog, or runtime rollout.

## Sharkey clock, input, and select revalidation - 2026-10-21

- Revalidated the exact row TransFem-org/Sharkey@2f1b726a80e0db8b5aa6273afb69c578882c1481. The upstream diff SHA256 is E4ADA910D8CB48BF777EEBBFA6998D92AF42FC32AC0D9D73D569FBE75A9EAB6C. Its current disposition remains native_clock_input_select_geometry_qualification_open.
- Canonical FE ui/input.tsx SHA256 96E269473078A543FB86E84698AB8E3F4B48BD30D8B7C01C7B7B6F2CE0E25B5B matches the local dist source map, but the public input-BY3xPYvV.js and map both return HTTP 404. The public root selects index-DP0zRBYC.js; canonical local dist selects index-D5eEBZdT.js. The live select JS and map return HTTP 200 and the map embeds canonical select.tsx SHA256 BAE952BB72D3F9F64C819B3E230955BB666F12A061D9645A4B56B3189CFC1DF3. The live relative-timestamp map embeds canonical source SHA256 FF58C80407321F1C9AF07A111BD18F3CBEEF2DDC8A754D9D4583B3B3F43C0E8E.
- The saved native-084 qualification receipt has 36 focused FE tests: 30 passed and 6 existing original-contract assertions failed. Its 8 browser scenarios passed with 80 control measurements and no browser signals; strict scoped ESLint passed. The receipt still records GlobalQualified=false and Deployed=false. These historical checks were not rerun.
- The upstream analog, digital, and Unix clock widget changes have no direct counterpart in the current FE component paths. The local relative-timestamp component has a distinct hidden-tab lifecycle contract. The matching live select and timestamp assets do not prove that input is deployed.
- Keep this row open until consolidated FE qualification and a verified immutable rollout include the input fix. No source, changelog, node, or runtime changed in this revalidation. The last reconciled API/UI count stays at 1,208 dispositioned / 204 open-revalidation / 1,412 total.
## Bonfire autogenerated changelog pointer revalidation - 2026-10-21

- Revalidated the exact row bonfire-networks/bonfire-app@5bd02b329e19bc59a4b3076f1b35b848fc64313e. The captured full diff SHA256 is 8e465c16532eba5605d47c4cae64699c2c44aebf281b2c074e13fc94ef4da3bb; it changes only docs/CHANGELOG-autogenerated.md.
- The diff contains 223 new full-SHA component pointers, 237 retained or reordered pointers, and no removed pointers. Exact repository/full-SHA join maps 12 of the new pointers to the current window ledger; their independent dispositions are 9 closed, 1 open, and 2 pending. The other 211 do not have exact identities in this 1,412-row window.
- The ledger now records bonfire_generated_changelog_reference_only_closed. This closes the generated index change only; the linked component rows keep their existing states. No Unfathomably source, changelog, or runtime update was indicated by this metadata-only commit.
- The API/UI view moves from 1,208 dispositioned / 204 open-revalidation to 1,209 / 203 / 1,412.
## Bonfire dependency refresh and component pin revalidation - 2026-10-21

- Revalidated bonfire-networks/bonfire-app@7d94f44c41a862ccdec5654a63b80d43ee6cf3d8. The captured parent diff SHA256 is e6dbbf4d10bc98a2f85b5db8091630735926b6e2a023de5b3bb571aef6da814f. It updates dependency metadata, lock entries, and translation URL references; it also changes the dependency clone helper to continue after a failed clone.
- All 18 changed Bonfire Git pins were resolved to exact component commit diffs and stored under E:\codex-state\bonfire-git-pin-review-20261021. Shared Hex packages present in the current BE lock are equal to or newer than the candidate versions. The optional LiveDashboard range is already satisfied by local 0.9.1; the ActivityPub component only widens that optional range. The Unfurl component only removes a debug print from a test.
- Other source changes are Bonfire group-circle ACL migration/visibility behavior, category auto-boost logging, a Bonfire activity deletion return contract, and ValueFlows event action presentation. Local group access uses audience enforcement and ReplyPolicy without the Bonfire circle/tier schema. Local BE preserves ValueFlows action fields, and FE already displays those fields. Remaining component edits are test isolation, migration ownership, or debug-output cleanup. The clone helper's swallowed error is not adopted because it conceals failed dependency fetches.
- The CSV row now records bonfire_dependency_refresh_no_local_gap_closed. This closes only the exact foreign dependency refresh row; linked component rows remain independently dispositioned. No local source, changelog, or runtime update was selected.
- The API/UI view moves from 1,209 dispositioned / 203 open-revalidation to 1,210 / 202 / 1,412.
## Bonfire notification event model revalidation - 2026-10-21

- Revalidated bonfire-networks/bonfire-app@e62209989dae2c86c45740f63caa7617e56bf88a. Its exact parent diff SHA256 is 7285F82124B5883972DD1E81E2D01B725DC0448477F1B02D945866404D961263. The parent adds typed status hydration and a tree preload, then pins 22 linked components.
- The notification-related component revisions add quote and quoted_update status payloads, activity-based notification classification, and audience-category delivery/preferences. Unfathomably already has per-account status subscriptions and maps current stored notification types to their relevant statuses. Its persisted type list and FE type list do not include quote or quoted_update, and its settings do not use Bonfire audience categories. Adding those types would require new local event and preference semantics, beyond this parent hydration change.
- The exact CSV row now records bonfire_notification_model_not_adopted_closed. This is a reviewed non-adoption; it does not claim equivalence for quote notifications or audience-category preferences. No BE/FE source, changelog, or live runtime changed.
- The API/UI view moves from 1,210 dispositioned / 202 open-revalidation to 1,211 / 201 / 1,412. The exact pre-edit ledger rollback copy is `E:\codex-state\native-api-ui-window-before-bonfire-notification-20261021-190800.csv`, SHA256 7A522A6F6C27DCBC83BBA31613845F2C35C643739BB4760C4DFD5478FE6AA872.
## Bonfire notification row scope clarification - 2026-10-21

- The retained exact owner crosswalk `E:\codex-state\unfathomably-matrix-tiered-20261002\ledger-native-api-ui-3712.csv` (SHA256 3ED44DECE5093F405CA0A1D70B42C7F1C29A3AB7FBDF00637A9DC0CA7416F2C2) records the hydration subset as already qualified and deployed in native1376, while leaving linked-component comparison pending.
- The current row disposition now closes only that pending component comparison. The previously deployed hydration subset is not presented as a new change, and this update makes no extra test, qualification, or rollout claim. Bonfire-only quote/quoted_update notification events and audience-category preferences remain outside the parity claim.
- The API/UI tally remains 1,211 dispositioned / 201 open-revalidation / 1,412 total. The exact rollback copy for this scope correction is `E:\codex-state\native-api-ui-window-before-bonfire-notification-scope-correction-20261021-190919.csv`, SHA256 73BE3A7B06CC004ADD77C4583B21A026181DBD8673B99AD9CA3D351B15E03384.
## Bonfire body-reader candidate source/live revalidation - 2026-10-21

- Revalidated exact row bonfire-networks/bonfire-app@1391e493268f9cc09395fed28bb0eb13089ccaf3. The native697 scoped receipt recorded 34/34 parser and deferred-inbox cases, source digest 442f9cbbfb7dbed8cacc4a2966bd66145a782a60d5792f1c6bfa02bbd08d3a0e, and a deployed-source manifest SHA256 ba0024d9f48436858350ada9e40a8b43e2b7c33464a9cca5e917f263c0d0acaa.
- Current canonical lib/pleroma/web/plugs/digest_plug.ex is SHA256 DED7052FE589C3037B9FAA01FB64678656F2B31E434718930B70A482F6F40812; both live nodes are 97b0333710b75433901914c77f2da491c5cdb6ecea6c27db1ac77b29e0a7f7d7. Canonical test/pleroma/web/plugs/digest_plug_test.exs is 7DF5E99C8A3F0591DC3A3B41FE0368FBA93169CD736A6D19251CD2CFCB5A6923; both nodes are 7a713f1285ef8d4e7d433e5651faed339c074cefdeddec43ba4e503d7f6406fd. byte_digest_parser_test.exs matches canonical and both nodes at FF42DDEBA78F363CC5CABC16CC99B0ACBA188AB9C3F36685C0E8F28D4797EA7D.
- Keep this candidate open: the prior scoped receipt does not qualify the current canonical/live source pair. social-a and social-b are ready. No BE/FE source, changelog, or live runtime changed. API/UI count remains 1,211 dispositioned / 201 open-revalidation / 1,412 total.

## Bonfire OTP 29.1.1 runtime candidate closure - 2026-10-21

- Revalidated exact row bonfire-networks/bonfire-app@5cc8ff150adfbc1ebf42eb37b4c2422eb09a00e1. Its primary diff SHA256 is eb08d0e18a3a7214a24f6672215eff796eba357ac798f7c528d0d42e8fe1a260; it advances OTP 29.1 to 29.1.1 and moves a foreign Bonfire Ghost pin.
- Canonical BE .tool-versions pins Erlang 29.1.1, local mix.lock does not contain bonfire_ghost, and both active BEAM processes run from the Erlang 29.1.1 installation. Both nodes are ready with two connected application nodes. The exact runtime candidate is qualified and deployed; the foreign dependency pin is not applicable locally.
- The OTP 29.1.1 advisories identify patched versions for the Sep 22 TLS 1.3 client authentication bypass and SSH channel exhaustion findings: [TLS client advisory](https://github.com/erlang/otp/security/advisories/GHSA-rgxr-4g4w-j875), [SSH advisory](https://github.com/erlang/otp/security/advisories/GHSA-qhcm-px9c-rvfh).
- The API/UI count moves from 1,211 dispositioned / 201 open-revalidation to 1,212 / 200 / 1,412.

## OTP 29.1.2 follow-up security status - 2026-10-21

- Erlang/OTP 29.1.2 was released on 2026-10-14 with OTP 29.1.1 as its predecessor. The official release lists erts 17.1.1, ssl 11.7.8 and stdlib 8.1.1: [OTP 29.1.2 release](https://github.com/erlang/otp/releases/tag/OTP-29.1.2).
- Current social-a and social-b processes still run OTP 29.1.1. OTP's Oct 14 advisories list 29.1.2 as patched for TLS 1.2 SNI session-resumption boundaries, TLS client ticket-store poisoning and GNU sparse tar extraction looping: [TLS SNI advisory](https://github.com/erlang/otp/security/advisories/GHSA-2g23-cgjh-34gq), [TLS ticket-store advisory](https://github.com/erlang/otp/security/advisories/GHSA-m5mh-q53w-67jq), [tar extraction advisory](https://github.com/erlang/otp/security/advisories/GHSA-phm5-m6cj-5382). The advisories describe configuration and input prerequisites; exposure in this deployment has not been determined.
- This follow-up is outside the frozen 2026-10-01 window and does not reopen the exact 29.1.1 candidate. It remains a separate runtime upgrade and qualification item; no OTP 29.1.2 build, source change, changelog update, or deployment ran in this revalidation.

## Bonfire GraphQL notification and Sentry configuration review - 2026-10-21

- Revalidated exact row bonfire-networks/bonfire-app@ded88a543ce220f236e4f87e0280676a94a496dd. The primary diff SHA256 is 406c999ddd3a29cbd0c4af6548f79f8c07fe8fc3a5a786b7ef6e9e4b32a0108f. Its seven files are Bonfire GraphQL config, Sentry callback registration, generated Mastodon API coverage metadata and four Bonfire translation files; no runtime callback implementation is in the patch.
- Canonical BE mix.exs and mix.lock have no backend Sentry dependency. The local Sentry reference is the frontend DSN used to build browser CSP. Local notifications use the Pleroma Mastodon REST schema and do not consume the Bonfire GraphQL type list. This exact patch is closed as no local runtime delta; no parity claim is made for Bonfire-specific notification events or server-side Sentry privacy.
- The API/UI count moves from 1,212 dispositioned / 200 open-revalidation to 1,213 / 199 / 1,412. Quote and quoted_update event behavior remains separately tracked under the e622 notification-model row.
- No BE/FE source, changelog, or live runtime changed.

## Discourse assignment crawler XSS candidate disposition - 2026-10-21

- Revalidated exact row `discourse/discourse@0eaa6e3d4bbf0691c27ad4c02ecedc833d3b1be3`. The primary diff SHA256 is `eeb853dbd8ad43da952e722da37e41a84f1c0302f2360418701079744533ab08`; it escapes the assignee display name in the Discourse topic print translation and adds a request regression.
- Unfathomably has no matching assignment/action-code feature or topic print route. Its static and email translated HTML interpolations escape dynamic nickname, client name, email, and token values. This closes only the Discourse assignment-print sink and makes no broader HTML safety claim.
- The exact row disposition is now `native_discourse_assignment_print_xss_no_local_surface_closed`. No BE/FE source, changelog, build/test, or live deployment change was needed for this foreign product-specific sink.
- Exact Native API/UI tally: `1,213 dispositioned / 199 open-revalidation` to `1,214 / 198 / 1,412`.
- Rollback copies: `E:/codex-state/native-api-ui-window-before-discourse-assignment-closure-20261021-233908Z.csv` and `E:/codex-state/native-api-ui-audit-before-discourse-assignment-closure-20261021-233908Z.md`.
## Pixelfed in-app registration limiter candidate disposition - 2026-10-21

- Revalidated exact row `pixelfed/pixelfed@da89fa8aeddcb37e994efd32b4ad96bdedf34480`. The primary diff SHA256 is `b6f8da0037361095dcc68fc7c326c6c8755bc33cb6298068d2892d4131fc5be0`; it changes the Pixelfed `/api/v1.1/auth/iar` attempts and decay lookups from process configuration to the admin cache.
- Unfathomably account creation uses `POST /api/v1/accounts` with `RateLimiter` name `app_account_creation`. The setting is present in the configuration schema and defaults, and an existing controller test covers the cap. ConfigDB values are transferred into application configuration when database configuration is enabled; `rate_limit` is explicitly marked reboot-required. The canonical default disables database configuration, and this pass did not inspect protected production overrides.
- Both live nodes show the same account-creation limiter and configuration values. Canonical/live `rate_limiter.ex` and `config/transfer_task.ex` hashes match. The account controller differs overall in the dirty worktree, but the relevant route limiter block matches both nodes. No test was run in this read-only review.
- The exact row disposition is now `native_account_creation_limiter_configdb_route_covered_closed`. This closes the Pixelfed-specific behavior comparison only. No BE/FE source, changelog, or runtime change was required.
- Exact Native API/UI tally: `1,214 dispositioned / 198 open-revalidation` to `1,215 / 197 / 1,412`.
- Rollback copies: `E:/codex-state/native-api-ui-window-before-pixelfed-registration-closure-20261021-234444Z.csv` and `E:/codex-state/native-api-ui-audit-before-pixelfed-registration-closure-20261021-234444Z.md`.
## Pixelfed display-name entity candidate FE contract revalidation - 2026-10-21

- Revalidated exact row `pixelfed/pixelfed@96fc975eb94c21433d8cb864750f810f6bd1cac4`, owned by `native-api-ui-008`. The retained upstream diff artifact SHA256 is `429B0DD60B2D959D60D5339CE2137F97349C268FB10CF06206441B82EB82A601`; the existing ledger evidence digest remains separately recorded in that row.
- The focused FE contract test `src/components/display-name.contract.test.tsx` passed 4/4 on Vitest 5.0.3 with `--maxWorkers=1`. The test SHA256 is `2738D2373A5423067C88A8F564C168FAC71BB0804B46578B010F893C63945EC9`; `src/utils/emojify.tsx` SHA256 is `CEB66E7D7EB80ADF5B400B9F8E88DDCB0AE692C237C707D21F226C125685FF17`. It covers ampersand text, literal entity spelling, entity-encoded script-shaped text, and image event-handler markup as literal display-name text.
- This is FE rendering evidence only. Backend name persistence and every server-rendered profile-name sink remain outside this run. Relevant BE formatter/template files are dirty, including `lib/pleroma/emoji/formatter.ex` SHA256 `CED4BDCA47284F6C337C2CF1078EE4803B1F572D056052C7F1F62A06A82D6ECA` and `lib/pleroma/web/templates/embed/show.html.eex` SHA256 `6DA0BC0C5D03EF4A3CB29161E4D9AAF9E408342F0DC69D1A262A0BD99C27E240`. No BE test, build, artifact, or live-source comparison ran. Keep the candidate open pending consolidated BE sink qualification and deployment.
- The ledger disposition remains `display_name_entity_native_storage_sink_comparison_pending`; the API/UI tally remains 1,215 dispositioned / 197 open-revalidation / 1,412 total. No BE/FE product source, changelog, or live node changed.
## Discourse MCP diagnostics candidate source-drift revalidation - 2026-10-21

- Revalidated exact row `discourse/discourse@62b892f6c32e12e926ce4869f04dbd9cef7674ce`, owned by `native-api-ui-012` and `native-api-ui-208`. Its upstream diff was fetched read-only and matched the ledger's evidence SHA256 `10A82120E8A1CD32C616C1C339E9AF749B69E77A3161A3FAC6484376F25556CF`. It changes only the Discourse MCP admin activity page and report: typed date range, common filtered scope for rows/counts/metrics, safe pagination behavior, accurate tool-call/error/rate-limit metrics, and no-latency display.
- Unfathomably has no MCP dashboard or MCP API surface. The native comparison selected scoped improvements to the existing ModerationLog instead of importing MCP. Historical native-208 evidence records 24/24 scoped cases for this owner and 70/70 cases in the retested cohort, with source digest `a297da167381a27d08323e446cb910ae45a113b48785af71c07f0b9ec3167995`; that report says `fullReleaseQualified=false` and `deployed=false`.
- Current canonical `lib/pleroma/moderation_log.ex` SHA256 `E0A4115F09B721A18C845A72EECC5A8059ABD4BED094775E56E04121FE3341D3` differs from the qualified snapshot `3BD2B805E4FC90D9C5B3F1D25B34D9314E4DF0B37C8A3C1DB58D85C9EC51250B`. Current `admin_api_controller.ex` SHA256 `5937A707BD0F08F4923B5CC84945A9E782C86EF46B898E376CFA9CB2567B4F5F` differs from snapshot `AE896AAE6D81989FBDF75B1A103E4C28E78D417758F7CB45A9CB51860E7DA5EA`. The prior test result therefore does not qualify today's canonical source. No current BE test, build, artifact, changelog, or live deployment was run.
- Keep the exact row open as `native_admin_log_date_scope_and_stable_pagination_qualification_pending`. The API/UI tally remains 1,215 dispositioned / 197 open-revalidation / 1,412 total.

## Pixelfed fully qualified local handle source revalidation - 2026-10-22

- Rechecked `pixelfed/pixelfed@b0027a5dfc60530fba5d22541103098bd391708f`. The fetched upstream diff SHA256 `B9E493F09D955AB65315E6F4A1B34DEB0CC1ED723C95E143EE70B892CABE14B6` matches the stored digest and only normalizes a fully qualified same-site username in Pixelfed account lookup.
- Canonical `lib/pleroma/user.ex` is SHA256 `B009CC36C63A842C55D151FE14FFBF2B1D82860D91A81903B5BA20D7B35A9786`; the local lookup strips one leading `@`, keeps exact nickname lookup first, and only falls back to a local account when the entire host matches case-insensitively. The modified `test/pleroma/user_test.exs` (SHA256 `FCFFB6759B2CDD6AA82FC69BD99B3C4B395DD6ACBA8917A55885E3434F1D57BA`) includes fully qualified and case-insensitive lookup cases.
- Both live nodes contain the same relevant function excerpt, while their installed `user.ex` SHA256 `B9257F3FEA3D863C12A4D81E25D278139AAABBBB50BADB587DA6064B0488C603` differs from current canonical. The source excerpt alone does not prove the active BEAM behavior. No focused test, build, changelog edit, or deployment was run. Keep this owner pending.
- API/UI tally remains at the last reconciled `1,215 dispositioned / 197 open-revalidation / 1,412 total`.


## Misskey 2026.9.1 security release-note disposition - 2026-10-22

- Revalidated exact row `misskey-dev/misskey@9129a3eb980407770e32e31789e57991b6d0f078`. Its primary diff SHA256 `96BA92212712D0EC593B44E1030F6FDB19D44B413D116D165AEF2FD983F3E82B` matches the stored digest and changes only `CHANGELOG.md`, adding a generic security-fix line.
- The same 2026.9.1 release sequence contains the explicit `[SECURITY]` Nodemailer 9.0.6-to-9.1.1 manifest update (`b16acdcd1c1c7ef72ac5f8a48b7aefb23fd3b506`, diff SHA256 `43F9191272ED372C486C0942F123D1889F187F210A4E687D84CFC3C611C20B85`) and the separate parameterized-SQL hardening patch (`b92a94eb9341f44ad68f5d2c73a489a322875319`, diff SHA256 `105837D71D876552E219E5C5D9346D4B35E539E1EF527649CCD85D8290FE5DF7`). The generic note does not identify which change it summarizes.
- Current local FE package/lock and BE Mix manifests contain neither Nodemailer nor TypeORM; local BE uses Elixir/Ecto. The SQL-hardening row remains separately open as `dynamic_sql_bound_mutation_native_qualification_pending`. Close only the changelog-only note as `misskey_security_note_foreign_stack_no_local_dependency_closed`; no local code, changelog, build, or live node changed.
- Exact Native API/UI tally moves from `1,215 dispositioned / 197 open-revalidation` to `1,216 / 196 / 1,412`.

## Mastodon shared workflow locale updates - 2026-10-22

- 083ac4bef6e6163b64355d40ced04ab390f72344 has an exact retained primary diff (SHA256 F6A02C91106654D947C402345BE9C5D32D09E74C032036EE554EA6145E7EFAD2). Added the Italian lists.exclusive_hint, which the local new-list form renders but the Italian catalog lacked. The three German updates are equivalent to existing wording; nan-TW is not a supported local locale.
- a93d4c87c3750d72346ab861b0f732965d2035e1 has an exact retained primary diff (SHA256 B58DB0415A23C46FF7202385641A8FCC927D7A4B95277F355E9C5F2081AB2B47). Updated the Finnish follow-request term to seurantapyyntöjä; kept local direct-message and tuuttaus terminology for the other changed keys.
- The locale JSON files parse after the edits. src/locales/fi.json is SHA256 1034F2BA23CFACF5EED6D59C67B8B704F3DF3804220C5B6AA4F8C1B302699ABC; src/locales/it.json is SHA256 99859D4B4777C5E834E42E5A9B57B3F31F33663236285417AC81626F7B04E7BF. Their byte-identical preimages are in E:\codex-state\native-api-ui-locales-before-mastodon-translations-20261022-002447Z.
- Source public/changelog.txt now records the locale update. The built dist/changelog.txt and both live FE artifacts still identify the prior release; build, release qualification and HA rollout remain pending while the shared FE task is active.
- Both ledger rows remain open as localized_workflow_message_partial_port_fe_qualification_pending. The reconciled Native API/UI tally stays at 1,216 dispositioned / 196 open-revalidation / 1,412 total.

## Discourse admin users list permission revalidation - 2026-10-22

- Exact primary diff SHA256 D20F8065355637C62AA0D8E18F9AA2524272BE7127D22F20851B277D1A44D664 changes Discourse's Ember admin list state to tracked/private fields, moves route setup to setupController, and adds an acceptance check for the moderators_view_emails presentation setting. It has no backend/API authorization change.
- Native FE uses React state for draft input and URL-backed committed search, scopes the account query by actor and filters, checks the admin:read:accounts OAuth scope, and fences requests to the active account. Focused current-source tests admin-account-scope and user-index-navigation passed 19/19 with one worker.
- Native BE protects /api/v1/admin/accounts with the users_read privilege and the admin:read:accounts OAuth scope. Its admin response includes email; the native FE list strips that administrative field before rendering and has no email display toggle. This closes the exact Discourse UI-state candidate as no-port; it does not alter or close the separate native admin API email-response policy.
- The exact row now records admin_permission_native_react_and_server_scope_no_port_closed. The Native API/UI view moves from 1,216 dispositioned / 196 open-revalidation to 1,217 / 195 / 1,412. No product source, changelog, build, or live deployment changed for this row.
- Focused test and source receipts are in E:\codex-state\native-api-ui-8839-admin-permission-revalidation-20261022.json.

## Misskey dynamic SQL hardening disposition - 2026-10-22

- Revalidated exact row `misskey-dev/misskey@b92a94eb9341f44ad68f5d2c73a489a322875319` and its complete retained primary diff (SHA256 `105837D71D876552E219E5C5D9346D4B35E539E1EF527649CCD85D8290FE5DF7`). The patch parameterizes TypeORM mutation expressions for reactions, poll votes, buffered aggregates, and verified-link arrays.
- In the native BE, emoji reactions are validated and built as ActivityPub records through `Pleroma.Web.CommonAPI` and the common pipeline. Poll voting is scoped by `write:statuses`, checks poll visibility, and persists Answer/Create activity records through the ActivityPub/Ecto path. Native profile code has no `verifiedLinks` equivalent. The exact foreign ORM interpolation pattern is absent from these native workflows.
- Current source anchors: `common_api.ex` SHA256 `2CDC0E60F46B60B89BF1BB0165AA3D3B6A8400DC6BBA88F03EC819488C2F9244`; `poll_controller.ex` `6946416A91AD671499FB923CD576635A8E4327FB6764F3B9A53BDF343F8BC8B6`; `builder.ex` `816410F49B5BD54A4D77CB2A4715037AF800AAD6996F763F8F443D23769A770D`; `pipeline.ex` `7192227A8A8C5045356E4BB613EA9AC84F3CA897C38334A1E6D55A0FC5A0CD10`; persistence implementation `activity_pub.ex` `C31D765D8F7D749F58A7B0BB85B6A7E2FDD39D0C9C03B4C95D3765B7813C37F1`. Existing poll/reaction tests were inspected but not rerun.
- Disposition is `misskey_typeorm_mutation_hardening_ecto_path_no_direct_port_closed`. The claim is limited to this exact candidate, not unrelated native SQL. No product source, changelog, build, or live rollout changed.
- Native API/UI owner tally moves from the last reconciled 1,217 dispositioned / 195 open-revalidation to 1,218 / 194 / 1,412.

## Fedify portable-media timeout fixture disposition - 2026-10-22

- Revalidated exact row `fedify-dev/fedify@5022f86a02f06789d3a6e0b750384e1389fbf23a` against the complete retained diff (SHA256 `E8A3DDFF4EA9C552AA9C2A95E2262B4F6CA6CE7178B172FB3F562AA4D7971A6C`). It modifies only one test fixture, increasing the gateway and outer timeout limits to improve scheduling margin. No API or production code changes.
- Closed as `foreign_test_timeout_fixture_only_no_native_runtime_port_closed`; this is specific to the upstream test runner and has no native product behavior to transplant. No source, changelog, build, test, or live deployment changed.
- Native API/UI owner tally moves from 1,218 dispositioned / 194 open-revalidation to 1,219 / 193 / 1,412.

## Hollo test SSRF override disposition - 2026-10-22

- Revalidated exact row `fedify-dev/hollo@ebd1ddff7946d97ddff8674da6cefdcc9eea1a61` and its complete primary diff (SHA256 `1B1B1B4DA191994D2A3183A65C6893DA12818270E8D61CFEC2F793BAF286630B`). The only changed file is `.env.test`; it enables private addresses for mocked `*.test` destinations. Production code is unchanged.
- Native test configuration selects `Tesla.Mock`. `Pleroma.HTTP.PublicAddress` maps non-IP hostnames in test mode to documentation fixture addresses while continuing to reject private IP literals by default. Existing `production_policy_test.exs` covers private destination and redirect rejection and exact-host operator allowlisting. The broader upstream test override is not needed in the native stack.
- Source hashes: `config/test.exs` `729909281BBD01E9FC222E115C3B9E9808C0991C64A9342D1046361A8390EA5C`; `public_address.ex` `1688D0CB15112E0A08206BFB57ED2319EE1A6A17CF477314E22976BAD84452F7`; `http.ex` `6C50657F745FFF1AEFC1DC95A92439D0E31529A9C409D4F293B1A2C9981F9B74`; `production_policy_test.exs` `B59E9DF51B09659EF2B617030D5151FE6748EE17D65104F540EBEDE566286D82`. Tests were inspected but not run.
- Disposition is `native_test_fixture_host_mapping_preserves_private_guard_no_port_closed`. It is limited to this exact test configuration change. No product code, changelog, build, test, or live deployment changed.
- Native API/UI owner tally moves from 1,219 dispositioned / 193 open-revalidation to 1,220 / 192 / 1,412.

## Fedify portable-request getter identity test disposition - 2026-10-22

- Revalidated exact row `fedify-dev/fedify@3bd7c39bf473bfcfd8f99c86ab6da531f087f27a` against its complete primary diff (SHA256 `078C545FFD71F582007FD505FEC75B9FE4C3A59BD2FB2E6F431ED39E0C734315`). The only change is in `portable.test.ts`: it captures two reads of a `portableRequest.id` getter before comparing identity.
- Native FE has no `portableRequest` API. Native BE accepts the `ap+ef61` URI scheme in its ActivityPub identity contract, but that contract is over immutable URI strings and does not expose JavaScript object-reference freshness. The test-only assertion has no direct native counterpart. No test was run.
- Native API/UI owner tally moves from 1,220 dispositioned / 192 open-revalidation to 1,221 / 191 / 1,412. No product code, changelog, build, or live deployment changed.

## Fedify inbox error hook report test disposition - 2026-10-22

- Revalidated exact row `fedify-dev/fedify@e8ede09918acadeb6303a13d01f3d20c68ea7bef` and its complete diff (SHA256 `8EF1B852F1A967B8AC4D5BEEAEAAD37BD210850D46374166B9A40B514067BC1C`). It adds a test for verified request reporting when both dispatch context creation and the error hook fail; it changes no Fedify runtime code.
- Native BE uses durable queue insertion as the synchronous acknowledgement boundary: successful insertion is acknowledged; enqueue failure returns 503 with Retry-After. A separate relayed Create path returns success only after object ingestion and has focused current-source tests for terminal/retryable fetch errors and safe origin diagnostics. The Fedify hook/report object has no direct native analogue. This no-port decision is limited to the exact test-only contract.
- Current source hashes: `activity_pub_controller.ex` `1C1AD65507B8BBA5A36FA8C9C947036ACAEA28710DD2764992116DB9D3C0E631`; `relayed_create_fetch_contract_test.exs` `614F7EDC98AD6CD63B3113EBECE030D76F873E72D0949DFD14E9C2E0C430F860`; `activity_pub_controller_test.exs` `5EF496DC521F0B021EA7CD5C0893562BBF7AB45CF4522E6F73421D16F167C3C4`. No tests were rerun.
- Disposition is `fedify_inbox_error_hook_report_test_no_direct_native_hook_port_closed`. No product code, changelog, build, or live instance changed.
- Native API/UI owner tally moves from 1,221 dispositioned / 191 open-revalidation to 1,222 / 190 / 1,412.

## Pixelfed block-sync sender test disposition - 2026-10-22

- Revalidated exact row `pixelfed/pixelfed@75a8d1562447c3974a38c373174dfef291c04ceb` against its test-only diff (SHA256 `109F8679969C26FA53A82732C14A16A8A8674EAB6116FD40E84A05940DA38D71`). It adds sender tests for per-destination signed disclosure, opt-in visibility, cache updates, duplicate queue coalescing, and not re-exporting imported blocks.
- Native `BlockSynchronization.Outbound` scopes hints to a managed local actor and a peer-specific disclosure policy. Existing native tests cover opt-in/revocation, local-only destination digests, immediate Block/Undo cache refresh, signed headers, and authenticated disclosure. Pixelfed's dedicated `DeliverBlockActivity` queue does not map directly because native hints are attached to ordinary outbound activities.
- Current source/test hashes: `outbound.ex` `F927BB615AB5B49B10A8A000786A4D23FBA7E11EA0A346E830C5AB773A83E923`; `policy.ex` `79E86671E4D7A2EF02ADB987735080E8B783F321DAA5CF684479008D5CFA3B37`; `outbound_test.exs` `7E493EDD7A11C76E36AAB848359F4C259254D132FA330974A6184D507C5D6A1C`; `endpoint_test.exs` `8F8F217C79F70E4E1C3C2C15B8E4AD41D6A87FB261A4D8BBB96076E48A536E5E`. Tests were inspected, not rerun.
- Disposition is `native_block_sync_sender_contract_source_covered_no_dedicated_queue_port_closed`. This closes only the test-only candidate. Full native block-sync release qualification remains open. No product source, changelog, build, test, or live instance changed.
- Native API/UI owner tally moves from 1,222 dispositioned / 190 open-revalidation to 1,223 / 189 / 1,412.

## Fedify relay delivery test comparison - 2026-10-22

- Revalidated exact row fedify-dev/fedify@498229f469645eb72a126c639469a47e0754c129 against the retained primary diff SHA256 E252D7442C7D8C2D628EE4ADCB4981DE437FB08450AED8C0F08BAF0B392CD1C7. It changes relay tests only: isolate inbox fixtures, assert exactly one matching Accept POST with the relay actor and original Follow body, and check the Fedify relay response.
- Current native relay_delivery_contract_test.exs has the corresponding remote-Follow-to-Accept contract, exact advertised inbox/body identity assertions, replay coverage, and no second delivery. follow_response_recovery_test.exs separately checks one persisted Accept activity. The fixed Fedify 202 status remains specific to its handler and is not imposed on the native AP endpoint.
- A prior native1884 receipt records 26 focused BE cases, including 5 relay cases, with warnings-as-errors; its pinned test SHA256 3A13B850F9F179525D8AA44675CCF9CD3EE8A0A20FA878DE373C53D56C49190B differs from the current file SHA256 EFE752CEA43B1B38235291340D5FB3E63BE78739C0D04A9F28254AE6EDFD684E. Current recovery test SHA256 is 4C75AD8F21318A715966C031FC19EEF1D8B7BC608D101B1A42582E5EE75716E3. No current test was run because this host has no PostgreSQL listener/service or Docker.
- Disposition is native_relay_follow_accept_delivery_source_covered_qualification_pending. Semantic comparison is complete; current source coverage is present, while current-source qualification and the broader BE release gate remain pending. No product code or changelog changed, and no deployment is claimed.
- Native API/UI owner tally remains 1,223 dispositioned / 189 open-revalidation / 1,412 total.


## Fedify proof-cardinality documentation candidate - 2026-10-22

- Revalidated Fedify commit `8882d398a86044a12de2c901fc5d4ea01ae5ecc9` against the complete documentation-only diff SHA256 `94F5093917AE325E35EC82AE5346559828E3365C147187CBEA3E6F4F6E044552`. The sole change is in `docs/manual/send.md`; it expands Fedify sendActivity proof-set cardinality rules to FEP-ef61 compatible identifiers on portable-object maps.

- Canonical BE `DataIntegrityProof` is used only by `forwarded_activity_verifier.ex` for inbound forwarded-activity verification; its envelope accepts one proof map and rejects arrays. `IdentityProof` verifies remote FEP-c390 statements and its file header explicitly excludes proof generation. The focused current-source test rejects compound proof arrays before fetching an actor key. The cited source and test hashes are recorded in the exact ledger row.

- Disposition: `fedify_portable_proof_send_docs_no_native_generation_port_closed`. This closes only the Fedify send-side documentation candidate; it does not relax native inbound proof cardinality. No product source, changelog, build, test, canonical FE synchronization, or live node changed.

- Native API/UI owner tally moves from 1,223 dispositioned / 189 open-revalidation to 1,224 dispositioned / 188 open-revalidation / 1,412 total.


## Fedify configured-theme button contrast source qualification - 2026-10-22

- Revalidated exact candidate `fedify-dev/fedify@131975880a3ee1efbe389642694c0f54590b94c0`; its primary diff SHA256 is `322011FBE21E7EC8088A5844A3E6D37A1D15571A43FD914B12AC9E527F6B2750`. The native theme/button implementation was tested against current source hashes recorded in the ledger.

- Focused command: `node node_modules/vitest/vitest.mjs run src/utils/theme-contrast.test.ts src/components/ui/button-contrast.test.ts --maxWorkers=1 --no-file-parallelism`. Node v24.16.0, Vitest 5.0.3; 2 files and 14 tests passed. The test and implementation hashes did not change during the run. Receipt: `E:\codex-state\native-api-ui-before-fedify-theme-contrast-qualification-20261022-011723Z\qualification-receipt.json`.

- This confirms palette foreground calculations and button class ownership in source. It does not qualify generated production CSS or real-browser computed contrast. Disposition remains `native_configured_theme_button_contrast_qualification_pending`; the Native API/UI tally remains 1,224 dispositioned / 188 open-revalidation / 1,412 total. No product source or changelog changed, and no build or live deployment occurred.

## Fedify configured-theme contrast controlled build receipt - 2026-10-22

- Built the canonical FE source into isolated staging at E:\codex-state\unfathomably-fe-contrast-stage-20261022-012000Z. Yarn 4.18.1 invoked Vite 8.3.2; the production client build transformed 3,432 modules and the service worker build completed. Exit status was 0. Pinned package, lockfile, Vite config, theme/button sources, locale outputs, and FE changelog hashes remained stable.
- Staged index.html SHA256 is 59F15B41FB92015FB6C759A1FB651961E674544AD72E20860E0317AF61233E29. Generated boot CSS SHA256 is C918722900A4D0162656C9FB289936B36B065F50929BBF579C0DE232493873AD. Staged changelog.txt matches public/changelog.txt at SHA256 12506D767525EFBA61F921822327996FF161F0E3791EDB8CF1E0848E30F6AA1F.
- This build strengthens generated-CSS evidence for fedify-dev/fedify@131975880a3ee1efbe389642694c0f54590b94c0. The 14/14 focused source tests remain the only executable contrast qualification. CUA reported no available browser or app; the headless Edge dump returned no DOM or process status and the hidden-process capture command was blocked by automatic review. The temporary preview and probe were stopped and removed.
- Disposition remains native_configured_theme_button_contrast_qualification_pending. No candidate tally change: 1,224 dispositioned / 188 open-revalidation / 1,412 total. No canonical dist, product source, product changelog, or live node changed in this build.

## Discourse MCP group read tools candidate disposition - 2026-10-22

- Revalidated exact ledger row discourse/discourse@a27a41cf6d6c1a596361e4d1601f88f81fad58bd against the official patch. Decoded patch content SHA256 is 
DE6B333428FE704A2E257DDCB71876A001F7490894C27A856BC3D6CB14ADFCC9
. The commit adds MCP group list, detail, member, membership-request, and post readers, a scoped group-read permission, a shared group-directory query, preloaded membership support, and an authorized created_at plus ID post cursor.
- Canonical Unfathomably BE has native group list and search, membership and request, and status routes. Group membership reads apply viewer privacy; membership requests require manager authorization; group-card counts redact hidden follower counts before cached protocol counts. Directory list/search order is by relationship recency, curation, interaction, or update time, not member count.
- Standard group timelines use activity-ID ordering and ID cursor predicates. Chronological Nostr timelines order by published timestamp and activity ID, resolve cursors against the authorized filtered group query, and apply the same tuple bounds. Existing group_cursor_scope_test.exs covers equal-time tie-breaking, backfilled publication order, hidden or foreign cursor anchors, intersecting bounds, and duplicate envelopes. group_membership_privacy_test.exs covers hidden member rows.
- No local MCP server or matching route exists, and no native group behavior gap was found. Disposition: 
native_discourse_mcp_group_read_tools_native_api_covered_closed
. This closes only this exact SHA; it does not close the broader Discourse lane.
- Native API/UI revalidation tally moves from 1,224 dispositioned / 188 open-revalidation to 1,225 dispositioned / 187 open-revalidation / 1,412 total. Existing tests were inspected but not run in this review. No product source, changelog, FE artifact, build, or live node changed.
- Current canonical evidence SHA256: federated_target.ex 420C600416B6DFA75454333C68F2430783BAFF9AEED75F0C987C99F023F6A7D8; federated_group_controller.ex 8516B95BA811F2B8A05111B952AE83695F25F5403856678A1913FAEF619C92E7; federated_group_timeline_controller.ex 1937E348904545C51230C40C228ADA4E51A2A8AB7B60FC012EDB010E1C906A15; federated_target_view.ex 606A616A04352A78BFA045E40E896DC13744AA4812E0945124DCEFC8EC443D4B; pagination.ex 310103EECFF674F49BF6B137BFEDA2A58545DB392539EF530D7C70EE137EDD10; activity_pub.ex C31D765D8F7D749F58A7B0BB85B6A7E2FDD39D0C9C03B4C95D3765B7813C37F1; group_membership.ex B2ED7E47B1DA3E52C1D77A6D86DA8FF6C3D846618E4B9A1754E5D041C2F32BDA; group_cursor_scope_test.exs 5A0A3173494BE2D76749D8FD8BFBDE15E58DC41BD153D17D3FE838E068BAF23A; group_membership_privacy_test.exs B83A8C694C172C06CA4B05D99894E290912D6A0337DEC719637810C5AAC96940.

## Pixelfed modern media type configuration candidate disposition - 2026-10-22

- Revalidated exact row pixelfed/pixelfed@961ef37fe9b7b28fa992030a031789a848e81a91. The upstream patch changes only .env.docker.example: it separates basic image MIME types from AVIF/JXL/WebP modern types and states that the modern set requires the Vips driver. The decoded patch content SHA256 is 
CFD2F43D46BBA8417FEB23A19D457588DA5F309EB3D8C4E1A39A0F3348AE9218
.
- Unfathomably uses different boundaries. Upload MIME is detected from bytes by Majic, transforms run through the configured Mogrify executable, and the media proxy has an explicit AVIF/WebP preview branch. The reviewed local path has no Vips or IMAGE_DRIVER selector, and no explicit JXL preview branch. The instance API reports application/octet-stream; FE upload inputs use server-provided MIME lists and the resizer has explicit JPEG/WebP behavior.
- Modern media support is not being enabled from declared MIME types alone. The exact Pixelfed Docker driver configuration has no direct local port, and the local runtime/browser decoder path is not qualified. This closes only this exact configuration example candidate; no broader claim about AVIF/JXL support is made.
- Disposition: 
native_pixelfed_modern_media_types_no_local_driver_port_closed
. No BE/FE product source, changelog, tests, build, artifact, or live node changed. The related source surfaces and their SHA256 values are listed in the retained review receipt.
- Native API/UI revalidation tally moves from 1,225 dispositioned / 187 open-revalidation to 1,226 dispositioned / 186 open-revalidation / 1,412 total.

## Discourse image caption locale and native translation service qualification - 2026-10-22

- Revalidated exact candidate discourse/discourse@ce771c0e6829a0586395317289c5c48ff5ed2d9c. The upstream Discourse AI patch validates one scalar locale and uses that same locale for caption authorization, lookup, and write. The local endpoint translates status content and does not provide localized image-caption editing; caption permission parity is not claimed.
- The exact existing test/pleroma/language/translation_input_cache_test.exs ran 19/19 in Elixir 1.20.1 / OTP 29 against canonical lib/pleroma/language/translation.ex. The small harness loaded the exact files and stubbed Config, Cachex with persistent_term, and HTML scrubbing. It covers scalar shapes, nil versus empty source identity, delimiter separation, provider identity, disabled providers, and no-provider behavior. Receipt and hashes: 
E:\codex-state\native-api-ui-translation-service-contract-20261022-015755Z\qualification-receipt.json
- The six existing status controller input tests remain unrun. _build/test/lib/pleroma/ebin/pleroma.app is absent, so a project Mix run requires building the BE test application. This batch did not run a full compile. The exact candidate remains qualification pending because controller integration is incomplete.
- Native API/UI revalidation tally remains 1,226 dispositioned / 186 open-revalidation / 1,412 total. No product source, changelog, FE artifact, full Mix build, or live node changed.

## Pixelfed private media permissions candidate disposition - 2026-10-22

- Revalidated exact row pixelfed/pixelfed@1c9cae3989654c41c9ea005039521ec7f659eff9 against its primary diff (SHA256 1b10ff822e05ba2f2471ea0d6f4f2fd59457ed94f593ae22b5d81773531febfd). The patch changes only Pixelfed private file mode 0600 to 0640 and directory mode 0711 to 0750.
- Native Pleroma uses a single configured local upload root. LocalStore publishes files through an exclusive staging file without a matching per-disk private/public mode selector. The documented BE service unit uses User=pleroma and Group=pleroma; the HA media contract says Syncthing runs as the Pleroma media owner on social-a, social-b, and the archive. That source/design contract does not identify a separate group reader that needs these wider modes.
- Disposition: native_pixelfed_private_media_permissions_no_group_mode_port_closed. No permission change is warranted because the Pixelfed Laravel disk setting has no native counterpart and the documented replica reader shares the media owner. The additional group read/list access has no demonstrated local consumer.
- This is source/design evidence, not a live check of node identities or current peer/NAS convergence. No live node was queried or changed; no product source, changelog, test, or build changed. Receipt: E:\codex-state\native-api-ui-pixelfed-private-mode-review-20261022-020257Z\review-receipt.json.
- Native API/UI revalidation tally moves from 1,226 dispositioned / 186 open-revalidation to 1,227 dispositioned / 185 open-revalidation / 1,412 total.
## Bonfire Ghost raw-body reader configuration candidate disposition - 2026-10-22

- Revalidated exact row bonfire-networks/bonfire-app@1391e493268f9cc09395fed28bb0eb13089ccaf3 against the primary diff SHA256 602fa4658ac498c350255ae513a382246ca4d3a57b3519fe588db0cb549fe575. The commit deletes only the Bonfire Ghost.BodyReader body_reader setting from config/jacobin.exs.
- The native BE endpoint config uses Pleroma.Web.Plugs.DigestPlug.read_body as the parser body reader. That reader preserves Plug.Parsers chunk reads, applies an inbox length bound, hashes the exact original body bytes and attaches digest metadata. The byte_digest_parser_test covers exact bytes, reserialized-body substitution and single parser consumption; its file header explicitly excludes a Ghost webhook receiver. No Ghost body-reader configuration or Ghost webhook consumer was found in native lib/config.
- Disposition: native_bonfire_ghost_raw_body_reader_test_config_no_port_closed. The native ActivityPub digest reader is already its own parser contract; the Bonfire Ghost HMAC configuration has no local counterpart. The existing native tests were inspected but not rerun. Separate current-source/live qualification remains outside this exact configuration-only candidate.
- No product source, changelog, test, build, FE artifact, or live node changed. Receipt: E:\codex-state\native-api-ui-bonfire-body-reader-review-20261022-020707Z\review-receipt.json.
- Native API/UI revalidation tally moves from 1,227 dispositioned / 185 open-revalidation to 1,228 dispositioned / 184 open-revalidation / 1,412 total.


## Discourse OpenID custom email claim trust-boundary candidate disposition - 2026-10-22

- Revalidated exact row discourse/discourse@74c44fbebe39131151e5eaff480c7ab423a9b807 against primary diff SHA256 0e250063f1eadd4fed456c963f172fb0660656144176a770175a51adeea30448. The patch adds an administrator-selected email claim for UserInfo or ID-token metadata, ignores missing/nonstring values rather than falling back, and warns that email used for matching must be verified by the identity provider.
- Native Registration binds external accounts by provider and UID. PleromaAuthenticator copies text-only provider email into the registration form as a prefill; it does not match or merge an existing local account by that email. The existing provider_registration_integrity_test covers a new subject with an existing account email remaining unbound.
- The optional Keycloak example sets uid_field to email, so the canonical configuration guide now warns that this UID is an account key requiring IdP-enforced uniqueness and ownership verification. It prefers a stable subject for new installations and warns that changing UID requires a planned registration migration. No generic custom-email account-match feature was added.
- Disposition: native_oidc_custom_email_claim_no_account_merge_port_documented_closed. This closes only the exact Discourse email-claim comparison. It does not certify the active social-a/social-b provider configuration or claim that Pleroma validates email_verified from a provider.
- BE configuration documentation and changelog were updated. Existing source tests were inspected but not rerun; no runtime code, FE, build, or live node changed. Receipt: E:\codex-state\native-api-ui-discourse-email-claim-review-20261022-021158Z\review-receipt.json.
- Native API/UI revalidation tally moves from 1,228 dispositioned / 184 open-revalidation to 1,229 dispositioned / 183 open-revalidation / 1,412 total.

## Discourse untrusted oEmbed sibling markup boundary candidate disposition - 2026-10-22

- Revalidated exact row discourse/discourse@dde8bc4fb6200139f5eff7e100b0f3e829d37ab3 against the primary diff SHA256 a128e973142d7125c1409da5d693adecea5b2bb4a54538dbbaa0a7d6f742db74. Discourse removes sibling markup and applies its configured iframe-origin policy to untrusted onebox HTML.
- Native BE EmbedHTML.sanitize accepts exactly one frame, validates the source URL, reconstructs a minimal iframe and discards all sibling nodes and caller-controlled attributes. The OEmbed and cached-card paths both pass through that sanitizer. FE sanitizeOEmbedHTML repeats the exact-one-frame reconstruction, and SafeEmbed only inserts it into a sandboxed srcdoc iframe after explicit user activation. Provider names are never treated as origin proof.
- Disposition: native_oembed_sandboxed_single_frame_sibling_markup_no_port_closed. The sibling style/overlay attack is already excluded by the native two-layer sanitizers. The local embed policy intentionally accepts arbitrary public peer hosts instead of a provider allowlist; this review does not claim DNS resolution, browser peer identity, or an origin allowlist.
- BE/FE test sources were inspected for sibling overlays, second frames, unsafe sources, provider-label independence, frame sandboxing, and reactivation after player changes. They were not rerun because active Node processes belong to the concurrent long-running task. No product source, changelog, build, or live node changed. Receipt: E:\codex-state\native-api-ui-discourse-oembed-boundary-review-20261022-021453Z\review-receipt.json.
- Native API/UI revalidation tally moves from 1,229 dispositioned / 183 open-revalidation to 1,230 dispositioned / 182 open-revalidation / 1,412 total.

## Discourse scheduled-publish validation failure comparison - 2026-10-22

- Revalidated exact row discourse/discourse@0f0e70998ca46873e96208412ad9edaa3747d9ea against primary diff SHA256 a9e35c87c20758e5c0ba2275915ec91928dc093ef3a6748266a3345ed056dfdd. The Discourse fix aborts publication when category/tag revision returns false so a rejected destination does not clear its timer, change visibility/timestamps, or record publication history.
- Native ScheduledActivityWorker obtains the current row under FOR UPDATE and owns a Repo.transaction around CommonAPI.post and ScheduledActivity.delete. Any post validation error rolls back before deletion. Added a BE worker regression with an empty scheduled status to check that the draft remains and the activity count is unchanged.
- The new test file passed an Elixir syntax-only parse. Its ExUnit/DB case was not run: canonical _build/test/lib/pleroma/ebin/pleroma.app is absent, no BE build was started, and active Node processes were left untouched. Changelog notes the test addition. No runtime code or live node changed.
- Disposition remains scheduled_publish_validation_failure_regression_added_qualification_pending until the focused database test and relevant release qualification pass. The Native API/UI tally remains 1,230 dispositioned / 182 open-revalidation / 1,412 total.
- Receipt: E:\codex-state\native-api-ui-discourse-scheduled-publish-review-20261022-021839Z\review-receipt.json.


## Discourse filtered bot PM unread parity comparison - 2026-10-22

- Revalidated exact row discourse/discourse@f673d157f3937c3358522849160bc4e5f07af9be against the official primary diff SHA256 cb32744824082b1052d16e5c2135ab298f63c981019bccae7ae8e0db7ba31fcb. The Discourse change applies its AI plugin's bot-PM custom-field predicate to personal inbox queries and PM tracking state used by unread/new reports and live events.
- Native Pleroma has no matching AI-bot PM flag in the reviewed conversation paths. Its inbox listing, unread count and unread aggregate all reuse Participation.visible_query, which applies direct-activity visibility with the current user as the blocking user. StreamerView rechecks latest_visible_activity_id at render time, and Streamer emits no frame when rendering suppresses the conversation.
- Existing visible_inbox_contract_test covers a blocked unread conversation remaining absent from the inbox, unread count, aggregate and stream. It also checks that an invisible Service sender remains visible for private alarm messages. The test source was inspected but not executed in this pass. No product source, changelog, build, FE artifact or live node changed.
- Disposition: native_hidden_conversation_unread_visibility_and_stream_parity_no_ai_bot_port_closed. This closes the visibility/count/stream comparison and does not claim native AI-bot DM filtering.
- Native API/UI revalidation tally moves from 1,230 dispositioned / 182 open-revalidation to 1,231 dispositioned / 181 open-revalidation / 1,412 total.
- Receipt: E:\codex-state\native-api-ui-discourse-hidden-unread-review-20261022T031000Z\review-receipt.json.


## Discourse group-list membership-query comparison - 2026-10-22

- Revalidated exact row discourse/discourse@fbada87188358fd72eb6abdcd2e4f13c921940fc against official primary diff SHA256 96b3ccadd00a73065f4154023cad02515b04bedd4943d505a8155193322f5096. The Discourse change supplies preloaded membership state to group-list permission checks to prevent per-row membership lookups while retaining its own moderator, administrator and group-visibility rules.
- Native GroupMembership.relationship_context deduplicates and batches group IDs, includes explicit entries for absent membership rows, and binds the immutable context to the viewer account ID. FederatedTargetView reuses a context only when it belongs to the current viewer and covers every group; otherwise it builds a fresh context. The group relationship query therefore distinguishes a loaded absence from an unqueried value and does not accept cross-viewer permission state.
- Existing group_relationship_context_test source covers the query-count bound from 2 to 40 groups, zero per-row lookup for loaded absent memberships, viewer isolation, administrator capability, and active/pending/banned/follow relationship semantics. Tests were not run in this pass. No product source, changelog, build, FE artifact or live node changed.
- Disposition: native_group_relationship_context_batched_and_viewer_scoped_no_port_closed. This closes the shared batching and viewer-bound state comparison; it does not import Discourse MCP endpoints or its distinct group permission rules.
- Native API/UI revalidation tally moves from 1,231 dispositioned / 181 open-revalidation to 1,232 dispositioned / 180 open-revalidation / 1,412 total.
- Receipt: E:\codex-state\native-api-ui-discourse-group-batching-review-20261022T022743Z\review-receipt.json.


## Discourse private-instance machine OAuth comparison - 2026-10-22

- Revalidated exact row discourse/discourse@211a65e4faba95a18fb1dd217cd94b5cb3e70cdd against the official primary diff SHA256 a95f708f6c3bcb68602c211f376accec41c39ddf9e2a844bb969bac5cd435477. The patch removes login-page redirects from MCP machine endpoints, MCP OAuth metadata and token endpoints while retaining MCP enablement, origin validation, bearer challenges and scopes.
- Native Pleroma has no MCP endpoint or MCP OAuth metadata surface in the reviewed router/config/source paths. Its OAuth routes already separate browser authorization from machine token exchange and revocation, and machine API pipelines require a public instance or authenticated user instead of redirecting API requests to HTML.
- Existing private_machine_o_auth_test source covers private-instance JSON errors without redirects, scoped bearer behavior, session non-bypass of endpoint scopes, public instance metadata and session-independent code/token/refresh/revoke operations. Existing o_auth_browser_resume_test covers credential-required authorization and retention of state, PKCE and requested scopes. Test sources were inspected but not run. No product source, changelog, build, FE artifact or live node changed.
- Disposition: native_private_instance_machine_oauth_policy_covered_no_mcp_port_closed. This closes the machine/browser auth boundary comparison without adding MCP routes or weakening OAuth requirements.
- Native API/UI revalidation tally moves from 1,232 dispositioned / 180 open-revalidation to 1,233 dispositioned / 179 open-revalidation / 1,412 total.
- Receipt: E:\codex-state\native-api-ui-discourse-mcp-oauth-review-20261022T022743Z\review-receipt.json.


## Discourse expired recurring-event date comparison - 2026-10-22

- Revalidated exact row discourse/discourse@a660cd1af6356bda5c90e387e54a2d9d7f005b91 against the official primary diff SHA256 369d068f76f5386d2bd6b94f4ae8b04b0016bd3651d4740b13188152eea8fac7. Discourse retains the last known occurrence when a recurrence ends and removes nil guards that rely on its required start date.
- Native remote event start/end dates remain optional wire fields. StatusView forwards them; FE date components ignore missing or invalid starts and preserve optional end times. EventCalendar converts a valid supplied offset to UTC and exports only the supplied event dates, without generating a recurrence rule or future occurrence.
- Existing event_calendar_test source verifies that expired recurrence metadata leaves known DTSTART/DTEND intact without an RRULE and that an undated event is rejected instead of assigned a synthetic date. Test sources were inspected but not run in this pass. No product source, changelog, build, FE artifact or live node changed.
- Disposition: native_optional_event_dates_survive_expired_recurrence_without_synthesis_no_port_closed. This closes the historical date-preservation comparison while retaining native optional-date behavior; it does not add recurrence scheduling.
- Native API/UI revalidation tally moves from 1,233 dispositioned / 179 open-revalidation to 1,234 dispositioned / 178 open-revalidation / 1,412 total.
- Receipt: E:\codex-state\native-api-ui-discourse-event-dates-review-20261022T022743Z\review-receipt.json.


## Discourse admin-onboarding draft boundary comparison - 2026-10-22

- Revalidated exact row discourse/discourse@0d7c58e67d04f0192fc11f099e9d2e915ac4a3eb against official primary diff SHA256 970755bf5bcd17f8c6eae88123e21aaaef21445e008d32595c6da6f47e67eb99. The peer workflow change carries a selected topic option into its draft/composer and only records completion after topic creation.
- Current native FE drafts bind account ownership to API origin, actor and account ID. Group composer identity fixes the group destination from the route during hydration and forces group privacy; Worlds draft keys also include template and target. Publish submission claims synchronously, fails closed when a required group destination is missing, and clears only a matching stored draft after a successful response. Existing FE test sources cover restoration, edited fields, target/template separation, destination teardown, account changes, stale publish responses and completion ownership.
- FE source and test files were inspected but not executed because active Node processes belong to the concurrent task. No product source or changelog changed in this pass; no FE build or live node changed.
- Disposition remains native_destination_bound_draft_restoration_publish_generation_covered_qualification_pending until the focused FE tests and release qualification run. The exact upstream comparison is recorded, but the candidate is not removed from open-revalidation.
- Native API/UI revalidation tally remains 1,234 dispositioned / 178 open-revalidation / 1,412 total.
- Receipt: E:\codex-state\native-api-ui-discourse-onboarding-draft-review-20261022T022743Z\review-receipt.json.

## Discourse topic-status workflow trigger comparison - 2026-10-22

- Revalidated exact row discourse/discourse@4e01a6f3631c49a7cebcad52fd96b2ad7ae3a5ec against the official primary diff SHA256 d2c3b7389b4b395b30da33c2be6c820e6da85459cc3d2f0ef1665230b5f10f5f. The Discourse patch adds workflow trigger nodes for topic close/reopen, archive/unarchive, list/unlist, category/global pin/unpin, and emits status events only when its topic updater detects a change.
- Native Pleroma has no topic schema or workflow trigger/node registry. Its closest status operation is post pin/unpin: CommonAPI sends ActivityPub Add/Remove through Pipeline, and SideEffects updates the actor featured collection, cancels expiration on pin, then restores the stored expiration on unpin. Existing test/pleroma/web/common_api_test.exs covers pin/unpin and expiration restoration.
- ActivityPub Lock/Undo changes an Object commentsEnabled field. Account/group lock controls follow approval, while GroupMembership moderation and GroupModeration federation update membership and publish moderation activities. Those semantics do not represent topic status transitions. Pipeline persists transactional effects through Repo.transaction and defers outer-transaction streaming through after_commit_stream; there is no native workflow event target or topic filter surface.
- Disposition: native_status_lifecycle_has_no_topic_workflow_trigger_port_closed. No workflow engine, topic model, or status event API was added. This closes the exact Discourse workflow comparison; it does not claim native topic close/archive/list behavior.
- Relevant native source and test files were inspected. Tests were not run because 24 Node processes from the concurrent task remain active. No product source, changelog, FE artifact, build, or live node changed.
- Native API/UI owner tally moves from 1,234 dispositioned / 178 open-revalidation to 1,235 / 177 / 1,412. This is one closure in the overlapping API/UI view of the historical ledger.
- Receipt: E:\codex-state\native-api-ui-discourse-topic-status-review-20261022T023720Z\review-receipt.json.

## Discourse anonymous MCP authorization prompt comparison - 2026-10-22

- Revalidated exact row discourse/discourse@ce1ea382ebb35e4f13dea653aa5a99f7c2fa9027 against the official primary diff SHA256 e5a58d2592b9aa2252568baac747c62997e3e20711211fcce8cd8c9f37583182. Discourse sends anonymous MCP authorization GETs to login, preserves the request, and rejects anonymous consent POSTs without creating a grant.
- Native GET /oauth/authorize already serves the anonymous login form with client, redirect URI, response type, scopes, state and PKCE fields intact. Existing test/pleroma/web/o_auth/o_auth_browser_resume_test.exs verifies login resumes the same grant, wrong PKCE does not consume the code, and anonymous consent cannot create a grant. The browser router exposes this OAuth flow, but the native router has no MCP authorization route.
- The native authorization handler checks the registered client and callback before creating a grant. State is returned with the code only after successful credential authorization; token exchange enforces the PKCE verifier. This comparison does not weaken native consent or introduce MCP protocol endpoints.
- Disposition: native_oauth_login_resume_already_covers_anonymous_mcp_prompt_no_port_closed. The native browser OAuth behavior already covers the portable login/resume contract.
- Relevant router, controller, OAuth state and test sources were inspected; tests were not run because the concurrent Node workload is active. No product source, changelog, FE artifact, build or live node changed.
- Native API/UI owner tally moves from 1,235 dispositioned / 177 open-revalidation to 1,236 / 176 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-anonymous-mcp-login-review-20261022T024142Z\review-receipt.json.

## Discourse silent post-linked badge grant comparison - 2026-10-22

- Revalidated exact row discourse/discourse@6d6919f342da4e2d5415d9a6bd2ac607d3bd4a62 against the official primary diff SHA256 eec86a24d7273ec38b2ba9a677787222d03299352d30feb4b16b5f6c4cb9532f. Discourse adds an authenticated badge grant linked to a visible post and an optional per-grant notification suppression flag.
- Native BookShelfEntry put/remove is local reading-state persistence for the authenticated account. Existing test/pleroma/web/mastodon_api/controllers/book_shelf_controller_test.exs asserts shelf add, move and remove leave Activity and Notification counts unchanged. There is no notification to suppress on this path.
- Public BookCatalogue updates queue a deduplicated books:catalogue refresh after commit. Existing test/pleroma/web/book_catalogue_stream_test.exs covers public-only events, authorized reader scope, duplicate coalescing and rollback suppression. ReadingCollectionMembership validates collection/actor/item authority inside a transaction before updating members. These remain quiet collection semantics, not badge grants.
- The native Nostr profile badge extension publishes profile badges derived from account tags; no post-linked badge-grant API or grant notification route was found. Disposition: native_bookshelves_already_quiet_no_post_linked_badge_api_port_closed. No foreign badge system or notification suppression flag was added.
- Relevant native source and test files were inspected; tests were not run due the active concurrent Node workload. No product source, changelog, FE artifact, build or live node changed.
- Native API/UI owner tally moves from 1,236 dispositioned / 176 open-revalidation to 1,237 / 175 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-silent-badge-review-20261022T024331Z\review-receipt.json.

## Discourse admin user sort and filter transition comparison - 2026-10-22

- Revalidated exact row discourse/discourse@ed476c74a12214deaeb21ab129eb194215e97d54 against the official primary diff SHA256 d15a0836ce2d73e1fcb95af4900d51ffc8df14e21b0afb268d0b22eabf711371. Discourse stores its activation filter in the URL and preserves filters when sorting or resetting a sortable admin users table.
- Native src/features/admin/user-index.tsx has a username query, fixed local/active/pending/disabled/silenced/suspended request filters and no sortable columns or activation filter. URL updates copy existing query parameters and hash; clear removes only the username criterion. The existing user-index-navigation.test.tsx source covers direct-link restoration, unrelated query/hash preservation, clear, focus and browser-history restoration.
- Disposition: native_admin_user_search_preserves_context_no_sort_port_closed. The native staff list has no sort control that could lose filters, and its existing username transition already preserves unrelated context. The untracked FE test file was left untouched.
- FE test source was inspected but not run because the shared Node workload is active. No product source, changelog, build, or live node changed.
- Native API/UI owner tally moves from 1,237 dispositioned / 175 open-revalidation to 1,238 / 174 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-admin-filter-sort-review-20261022T024600Z\review-receipt.json.

## Discourse username and email ownership oracle comparison - 2026-10-22

- Revalidated exact row discourse/discourse@e1433061b98d502e5946aef1f201a4176fb17cce against the official primary diff digest recorded in the ledger, SHA256 6395601a9b781c9c06b2b0aba049d15cb423c4c46472b0df85d673aecbbd653a. The patch prevents anonymous and non-admin `check_username` requests from using arbitrary user IDs or supplied emails to disclose staged-account associations or distinguish existing IDs from missing ones. It preserves authorized account changes and the configured staged-signup flow.
- Native BE has no equivalent email-availability or `check_username` route and no `for_user_id` parameter. `GET /api/v1/accounts/lookup` accepts `acct`, applies `User.visible_for`, and returns the account view. Email is serialized only when the viewer is the same account. FE registration checks a handle using this public lookup. The optional Mongoose IM `GET /user_exists` checks an exact active local nickname only; it is rate-limited and configured off by default. The username-existence behavior is separate from private email and user-ID checks. Disposition: native_public_handle_lookup_no_private_email_or_user_id_oracle_port_closed.
- Native BE/FE source comparison only. Tests were not run; no product source, test, changelog, build, or live node changed.
- Native API/UI owner tally moves from 1,238 dispositioned / 174 open-revalidation to 1,239 / 173 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-username-oracle-review-20261022T025012Z\review-receipt.json

## Discourse site-setting workflow action comparison - 2026-10-22

- Revalidated exact row discourse/discourse@b81bee142d364526b432788251986871952b5ddb against the official primary diff digest recorded in the ledger, SHA256 5712dfc6b62ffe624515f9243c8c16f9444d671474102f7ff63c53402e67e634. The Discourse change adds a workflow action for changing site settings and requires a separate review of setting allowlists, validation, attribution, secrets and no-op behavior.
- Native workflow discovery is a GET-only catalog of federation participation families; it does not execute admin actions. Native config updates are a separate ConfigController path requiring `admin:write`, database configurability and the configured setting allowlist. It validates and persists a batch transactionally and derives the logged actor from authenticated `conn.assigns[:user]` or `admin_token`; no request-supplied actor is accepted. ConfigDB update call sites are the admin path and frontend installer; no janitor or remote claimed-actor settings path was found. There is no native workflow action runner to attach this operation to. Disposition: native_federation_workflow_catalog_has_no_admin_action_runner_port_closed.
- Native BE/FE source comparison only. Tests were not run; no product source, test, changelog, build, or live node changed.
- Native API/UI owner tally moves from 1,239 dispositioned / 173 open-revalidation to 1,240 / 172 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-settings-workflow-review-20261022T025233Z\review-receipt.json

## Discourse theme translation workflow comparison - 2026-10-22

- Revalidated exact row discourse/discourse@811c607d3e405356d71a6233f3349316dfdaa935 against the official primary diff digest recorded in the ledger, SHA256 5f21d91511383b0373adf06cb8a8c3c12f2921cdb1a63fa0045df2c8a30ebb07. The Discourse change confirms target languages before an AI-assisted theme text translation/import workflow and protects manually edited values during asynchronous writes.
- Native BE/FE has no theme-text translation importer or background theme-edit job. Native status translation is a separate user action through the status translation API. The native workflow catalogue describes federation participation and does not manage theme text. There is no editable theme hydration owner for which the Discourse safeguards apply. Disposition: native_has_no_theme_translation_job_or_importer_port_closed.
- Native BE/FE source comparison only. Tests were not run; no product source, test, changelog, build, or live node changed.
- Native API/UI owner tally moves from 1,240 dispositioned / 172 open-revalidation to 1,241 / 171 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-theme-translation-review-20261022T025332Z\review-receipt.json

## Discourse embedded-comment URL alias comparison - 2026-10-22

- Revalidated exact row discourse/discourse@b3b4111b252c898ab64b017db3cfdcb8f48169c0 against the official primary diff digest recorded in the ledger, SHA256 cc37465c354117ade6183d3d767e478f1e9c79a3247ff29f0d772733853a750a. The upstream change persists aliases for Discourse TopicEmbed URLs so its embedded-comment lookup and retrieval can find the canonical topic while retaining TopicEmbed access checks.
- Native has no TopicEmbed/comment endpoint. Its separate `NativeObjectResolver` persists a human URL only after ordinary ActivityPub/MRF/object validation and a successful visibility/resource result. Alias lookup resolves the current object, rechecks status visibility, rejects missing objects, and uses a seven-day verified binding. HTML canonical links remain resolution hints under normal origin and identity containment. This protects native object resolution without importing the Discourse embedded-comment alias subsystem. Disposition: native_object_url_aliases_cover_resolver_no_discourse_embed_port_closed.
- Native BE source and existing fetcher test-source comparison only. Tests were not run; no product source, test, changelog, build, or live node changed.
- Native API/UI owner tally moves from 1,241 dispositioned / 171 open-revalidation to 1,242 / 170 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-embed-alias-review-20261022T025454Z\review-receipt.json

## Fedify request-body adapter comparison - 2026-10-22

- Revalidated exact row fedify-dev/fedify@b789935e327d269ffef9dbaa12455d19535809fb against the official primary diff digest recorded in the ledger, SHA256 dc99a0fcf7cf4c49d04a9063153968a28a9e245a0d194263a453b98ac3910112. The upstream change addresses lazy body adapters for Node Koa/Express/Fastify request streams and route pass-through.
- Native BE uses Plug.Parsers as the HTTP body owner and delegates reads to DigestPlug. The reader returns each chunk to the parser while accumulating SHA-256 and validates Content-Digest after the final chunk; inbox parsing retains its independent 16 MB limit. Existing test source covers raw JSON bytes, repeated body-reader chunks, parser single-consumption, and live Plug.Cowboy wire requests with JSON, forms, multipart uploads and unclaimed binary bodies at 1 KiB and 512 KiB. Native has no Node request-stream adapter to port. Disposition: native_plug_parser_and_digest_reader_cover_body_ownership_no_node_adapter_port_closed.
- Native BE source and test-source comparison only. Tests were not run; no product source, test, changelog, build, or live node changed.
- Native API/UI owner tally moves from 1,242 dispositioned / 170 open-revalidation to 1,243 / 169 / 1,412.
- Receipt: E:\codex-state\native-api-ui-fedify-request-body-review-20261022T030120Z\review-receipt.json

## Discourse narrow event description layout HA qualification - 2026-10-22

- Reconciled exact row discourse/discourse@e656c0306a536cc30fa7ae002cee381dba1aa348 using the current canonical row and the named exact-owner receipt. The upstream change wraps long event descriptions at narrow widths; the accumulated source comparison records shrinkable, anywhere-wrapped event details and header.
- The exact owner ledger SHA256 is 17CD3096BFADFA5B997D7ADEBAA9C8B69E8D51A23D2A331D082C8D0A7B6F1FBE. Its owner progress receipt names only this upstream SHA and records 62 focused cases, strict lint on 13 files, full typing, one production build, and eight private-API compiled-browser cases at 320, 390, and 1280 pixels with zero browser errors or writes. The same 1,969-asset FE artifact was delivered B then A; the FE changelog was updated. This does not claim global page coverage or a full-suite run.
- Disposition: native_event_details_layout_ha_qualified_closed. This closes only the exact narrow event-layout candidate.
- Native API/UI revalidation tally moves from 1,243 dispositioned / 169 open-revalidation to 1,244 / 168 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-event-details-close-20261022T031057Z\review-receipt.json.

## Discourse event-summary text fallback implementation state - 2026-10-22

- Revalidated exact row discourse/discourse@995155b8c53985ba90f573f98291c0e43bb90b7f against the authored patch SHA256 d597e36d3e8c39911f45c300d58b5e37595b0344f7d92842562c6c2d6a6e1a01. The peer patch preserves event name, start/end, location, safe event URL and description in Markdown output, with all-day and malformed-date cases.
- Canonical BE already contains Pleroma.EventText plain/Markdown/HTML projection with bounded text and URLs, malformed-date preservation, safe link selection and separate authored-body handling. It is wired into Mastodon API text, RSS/Atom, email, ATProto, Diaspora and Nostr; the exact BE changelog.txt has an Unreleased Event text fallbacks entry.
- Source and test-source hashes are preserved in the receipt. Tests were inspected but not run; no execution receipt was found in the searched event-specific receipt/log paths. The event-workflow owner receipt records BE release uf-native2105-orphan-media-recovery-be-20261015; the module and delivery-test files have later source timestamps (2026-10-16 and 2026-10-19), so that receipt does not qualify them. Runtime qualification, complete BE changelog release synchronization, and B-to-A deployment remain pending.
- Disposition: typed_event_text_fallback_implemented_qualification_pending. This records the implemented source and its unresolved execution/release gates; the Native API/UI open/revalidation count is unchanged.
- Native API/UI revalidation tally remains 1,244 dispositioned / 168 open-revalidation / 1,412 total.
- Receipt: E:\codex-state\native-api-ui-discourse-event-summary-fallback-20261022T031848Z\review-receipt.json.

## Matrix continuation 2026-10-22 (GoToSocial/Lemmy/Mastodon and media-preview qualification)
- Revalidated GoToSocial `main` at `311ceca...` and Mastodon `main` at `9390d7...`; patch-reviewed Lemmy personalized-RSS privacy commit `75c14a...`. Local mappings found existing containment/normalization, no equivalent personalized RSS route, and existing modal horizontal clipping. No direct source change was justified. The GoToSocial all-URI host check remains open pending a concrete cross-host fixture; do not count this as covered.
- The Iceshrimp.NET linear-light preview adaptation remains unqualified: focused tests could not reach ExUnit because `:majic` compilation lacks Erlang `ei.h` on this Windows toolchain. No package installation was attempted.
- This batch changes no runtime source or changelog and does not change matrix completion counts. Last recorded snapshot remains 32/51 current source heads refreshed (19 to refresh); latest Native API/UI tail is 1,244 dispositioned / 168 open / 1,412, a separate overlapping queue.
## Discourse experimental user sidebar navigation comparison - 2026-10-22

- Revalidated exact row discourse/discourse@ac93ba0c34bf9a682905ce71de70cb6798ca0bc7 against the official authored diff. Its recorded SHA256 0eda84ee0379ec714f9c257d8b3ec42ce59b58f5a9d2404c81fff11d8fc24308 matches the retrieved primary diff. The change adds a site setting and a 765-line experimental Ember sidebar panel with profile/activity, notification, invitation, preferences and private-message routes, plus route entry/restore handling.
- Native FE has a separate application-level sidebar and mobile thumb navigation for supported top-level destinations, with account/feature gating and unread counts. The profile page owns its own inline posts/replies/media/likes/world tabs; separate settings routes own capability-aware preferences. Existing profile identity test source preserves route suffix/query/hash and prevents stale account display during replacement. This is a different navigation architecture, not a missing backend/API contract.
- Disposition: native_distinct_user_navigation_routes_no_experimental_sidebar_port_closed. The experimental Discourse sidebar is a UX comparison; no specific native route or supported workflow is missing. No source changes or tests were made/run.
- Native API/UI tally moves from 1,244 dispositioned / 168 open-revalidation to 1,245 / 167 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-user-sidebar-review-20261022T032244Z\review-receipt.json.
## Fedify embedded parse suppression comparison - 2026-10-22

- Revalidated exact row fedify-dev/fedify@02e1dadd967cc8a0d479c90cbbbe67a2b1351fc9 against the official authored diff. SHA256 09163a991bb1a2b28543e7f4f182b4a9ea5f494215232047f18e533fd0d0f420 matches the retrieved patch. The runtime change teaches generated vocabulary accessors to honor suppressError for malformed cached embedded JSON-LD values, skipping failed list members or returning null from singular accessors while preserving strict default behavior. The rest of the large diff is generated snapshots and focused tests.
- Native BE has no Fedify vocab-tools dependency or generated accessor layer. Its ActivityPub ArticleNotePageValidator uses independent typed changesets: malformed optional tags/replies are normalized away, optional media items are individually checked and bounded, and parent actor/address/origin checks remain strict. Existing test source covers malformed non-list attachments and replies dropping without a crash. This matches the relevant optional media safety goal without importing Fedify's accessor API.
- Disposition: native_optional_fields_typed_and_bounded_no_fedify_accessor_port_closed. No native parser gap was identified for this exact accessor fix. Source/test inspection only; tests were not run and no source, changelog, build, or live node changed.
- Native API/UI tally moves from 1,245 dispositioned / 167 open-revalidation to 1,246 / 166 / 1,412.
- Receipt: E:\codex-state\native-api-ui-fedify-suppress-error-review-20261022T033100Z\review-receipt.json.
## Forgejo code suggestion workflow comparison - 2026-10-22

- Revalidated exact row forgejo/forgejo@d5bdceeaed65473c5c76ab58c844d52e26b30d6b against the official authored diff. SHA256 7c3341f1bdb23478c21905a54e5548d65733387f426e0686018b51f8f0cc89a3 matches. The patch adds code-suggestion markup, pull-review/editor handlers, service-side suggestion validation/application, UI batch flows, and integration/E2E coverage for Forgejo's Git review workflow.
- Native FE/BE support local-first ForgeFed discovery of public repositories, projects, tickets, commits, patches, releases and pushes, and can compose issues for local projects. The BE discovery boundary explicitly excludes cloning and forge writes. Native does not host Git repositories, show pull-review diffs/comments, or apply suggested source edits. The upstream workflow has no matching native route or mutation contract.
- Disposition: native_forgefed_discovery_no_git_review_editor_port_closed. The code-host review/editor feature is outside the native social and ForgeFed discovery workflow; no code-hosting feature is proposed. Read-only patch/source comparison only; no tests or product files changed.
- Native API/UI tally moves from 1,246 dispositioned / 166 open-revalidation to 1,247 / 165 / 1,412.
- Receipt: E:\codex-state\native-api-ui-forgejo-code-suggestion-review-20261022T033500Z\review-receipt.json.
## Forgejo dropdown and modal workflow comparison - 2026-10-22

- Revalidated exact row forgejo/forgejo@8f0a24a073923b6de5446828833ccb60bb9dfb6b against the official authored diff. SHA256 fb8582d1f828706df8ac3e93c09bec28b3bdc61ae68431483ee6a8bcc47c0cd6 matches. The patch converts many Forgejo HTML templates and JS handlers from details-based dropdowns to native dialog/popover markup, and revises corresponding modal and dropdown styles and tests.
- Native FE already owns a separate dropdown component and touch action-sheet/modal path. The desktop component handles ArrowDown/ArrowUp/Home/End/Escape/Tab, checks that the menu reference exists, skips disabled items, closes before action handoff, and restores focus. Existing keyboard and disabled-action tests cover these paths; ModalRoot owns modal Tab containment and focus restoration. Forgejo's platform markup migration does not map to a missing native interaction contract.
- Disposition: native_dropdown_keyboard_and_focus_contracts_present_port_closed. No native UI code was changed and tests were not run; this is a read-only patch/source/test comparison.
- Native API/UI tally moves from 1,247 dispositioned / 165 open-revalidation to 1,248 / 164 / 1,412.
- Receipt: E:\codex-state\native-api-ui-forgejo-dialog-dropdown-review-20261022T033900Z\review-receipt.json.
## Pyfedi reposter filter and moderation diagnostics comparison - 2026-10-22

- Revalidated exact row rimu/pyfedi@65a6a79acdfff638f2cd1fa1bb528ae1e380fe6a against the official authored diff. SHA256 bdf6af91ea6fb659dc947b35a8d9d0ef2b5f40f3825a47c039e9bebf0f43f070 matches. The patch adds a reposter actor declaration, account preference, filtering at Pyfedi post-listing routes, and a separate set of challenge-vote/name-cluster diagnostics and SQL session timeouts.
- Native BE exposes the explicit actor reposter boolean. Native FE has a Home-only show/hide preference, applies it to HTTP timeline selection and streamed home updates, and uses the account that introduced a boost. Existing test source covers explicit metadata, stream queueing, HTTP selection and nested boosts. The preference label scopes this behavior to Home; no API/RSS mutation or bot-based inference is introduced.
- The broader Pyfedi vote diagnostics rely on namesake/challenge-vote tables and routes; the searched native admin router/migrations have no corresponding diagnostics owner. Those Pyfedi-specific database and workflow changes do not establish a native runtime port.
- Disposition: native_explicit_reposter_metadata_and_home_filter_covered_closed. The candidate's repost-filter behavior is covered by the native Home preference and actor metadata path; ancillary Pyfedi moderation diagnostics have no matching native feature owner. Source/test inspection only; tests were not run, and no product source/changelog/build/live node changed.
- Native API/UI tally moves from 1,248 dispositioned / 164 open-revalidation to 1,249 / 163 / 1,412.
- Receipt: E:\codex-state\native-api-ui-pyfedi-reposter-review-20261022T034300Z\review-receipt.json.

## WordPress ActivityPub Gutenberg quote block comparison - 2026-10-22

- Revalidated exact row Automattic/wordpress-activitypub@4f8babf2bf29799d86c4304aab3a125c9e518331 against the official authored diff. SHA256 ABAE4E14B34D6002567AF4ED01F2CFE63F549406233A1445B573DF4D2CED4A69 matches the ledger digest.
- The patch adds a WordPress Gutenberg quote block with arbitrary-URL and oEmbed preview, quote-intent editor glue, and REST interaction/proxy support. Native BE already implements FEP-044f QuoteRequest and QuoteAuthorization validation, policy decisions, approval/rejection/revocation, authorization documents, and quote API flows. Native FE composes from a selected, resolved status and renders pending, accepted, rejected, revoked, and safe link-only states.
- Native author decision controls scope asynchronous completion and errors to the current status/state; existing BE/FE test sources cover quote ownership, authorization lifecycle, stale decisions, and unmount behavior. Test sources were inspected but tests were not run. An interactionPolicy preview is advisory and does not grant authorization.
- Disposition: native_fep044f_protocol_covered_wordpress_gutenberg_quote_block_no_direct_port_closed. The Gutenberg editor block and arbitrary URL/oEmbed entry are WordPress-specific; native compose does not claim arbitrary URL support. No missing native FEP-044f protocol or authorization contract was found.
- Native API/UI tally moves from 1,249 dispositioned / 163 open-revalidation to 1,250 / 162 / 1,412.
- No product source, tests, build, changelog, FE synchronization, or live node changed.
- Receipt: E:\codex-state\native-api-ui-wordpress-quote-review-20261022T033815Z\review-receipt.json.

## Native API/UI WordPress quote owner marker correction - 2026-10-22

- Corrected exact row Automattic/wordpress-activitypub@4f8babf2bf29799d86c4304aab3a125c9e518331. The closure evidence now retains owner marker native-api-ui-013 so the row remains joined to the underlying open/revalidation snapshot.
- Disposition and tally are unchanged at 1,250 / 162 / 1,412. Only the Evidence cell for this SHA changed; all other ledger cells and rows were byte-preserved.
- The prior closure receipt remains at E:\codex-state\native-api-ui-wordpress-quote-review-20261022T033815Z\review-receipt.json. Its retained prepared CSV and audit are used as the rollback preimage; no duplicate full-size backup was created.
- No product source, tests, build, changelog, source synchronization, or live node changed.
- Correction receipt: E:\codex-state\native-api-ui-wordpress-quote-owner-marker-20261022T034014Z\correction-receipt.json

## Discourse CAPTCHA admin configuration test comparison - 2026-10-22

- Revalidated exact row discourse/discourse@d8d59f720e4d9a2687a94984ed1c927f1ebd4933 against the official authored diff. SHA256 0ED6640AC3BC98EB1F3CBFEF338813DAF224BF2B9DCCFF275A0BDA58009A0B21 matches the ledger digest.
- The patch tests saved hCaptcha/reCAPTCHA site and secret keys from a Discourse plugin admin page, with server-side configuration identity checks, rate limiting and provider-specific widget cleanup. Native BE/FE already provide a local-admin challenge and verification flow while enforcement is disabled, protected by admin-write scope, an active local-admin guard, bounded inputs and a rate limiter. It does not create accounts or change signup policy.
- Native CAPTCHA providers are local image challenges and KoCaptcha. The hCaptcha/reCAPTCHA saved-key workflow has no native provider settings to validate. Existing native BE/FE test sources cover admin gating and the isolated challenge flow; test sources were inspected but tests were not run.
- Disposition: native_captcha_test_flow_covered_external_provider_keys_no_direct_port_closed. The candidate overlaps the native admin diagnostic purpose; its provider-key verification and JavaScript widget lifecycle are specific to Discourse integrations. Owner marker native-api-ui-013 is retained.
- Native API/UI tally moves from 1,250 dispositioned / 162 open-revalidation to 1,251 / 161 / 1,412.
- No product source, tests, build, changelog, FE synchronization, or live node changed.
- Receipt: E:\codex-state\native-api-ui-discourse-captcha-review-20261022T034418Z\review-receipt.json

## WordPress ActivityPub rate-limit contract comparison - 2026-10-22

- Revalidated exact row Automattic/wordpress-activitypub@f526c581ee3bbc312dd2188f23cfe43eebcf564c against the official authored diff. SHA256 16814206D61AFDA9BD13814DE573F5DFF2C61A3767150310A1DCD4127F8C886C matches the ledger digest.
- Native BE already emits the caller-bound RateLimit-Limit/Remaining/Reset, Retry-After and private no-store contract; atomic per-node admission is keyed by the actual caller and configured limiter, and existing source tests cover request accounting and headers. Status actions and OAuth authorization/token exchanges already use these limiters.
- A source comparison found GET /ostatus_subscribe performs remote status/account fetches without an explicit rate limiter. This is accepted as an implementation gap. The native media proxy uses signed URL and fetch admission, so the WordPress arbitrary-URL /proxy behavior is not treated as the same route.
- Do not copy the upstream transient get/set counter: it is not atomic. Native Cachex increments are local to each BE node; the accepted remote-follow limit needs a cluster-shared counter design before HA qualification. Both owner markers native-api-ui-013 and native-api-ui-164 are retained.
- Disposition: native_remote_follow_rate_limit_gap_accepted_implementation_pending. This review is source-only; tests were not run and no product source, tests, build, changelog, synchronization, or live node changed.
- Native API/UI tally moves from 1,251 dispositioned / 161 open-revalidation to 1,252 / 160 / 1,412.
- Receipt: E:\codex-state\native-api-ui-wordpress-rate-limit-review-20261022T034720Z\review-receipt.json.


## Native API/UI WordPress ActivityPub admin feed loader comparison - 2026-10-22

- Revalidated exact row Automattic/wordpress-activitypub@d7ea1855344f7dad963baa54f7284fc3f257bb2c against the official authored diff. SHA256 3D32175BC227A8A4A2FE08C5AA52D85B85D7B05CBC6FC1633AAF30C0FF77EB59 matches the ledger digest.
- The patch warms WordPress core-data ap_post records for the plugin-admin Social Web feed, shares its resolved query with the DataViews stage, adds before/after date filters and moves selected-post inspector state into the URL. Generated build artifacts were excluded.
- Native FE Worlds is a viewer-scoped user timeline loaded by Redux cursor actions and kept current by the native stream. It has no WordPress core-data store, ap_post administration table or same selected-record inspector. The upstream behavior has no direct native route owner; adding the WordPress-style warmup to the native streaming lifecycle would be speculative without cold-load evidence.
- Disposition: native_wordpress_admin_feed_route_loader_platform_specific_no_direct_port_closed. Source review only; tests were not run. No product source, test, build, changelog, canonical synchronization or live node changed. The FE tree has concurrent edits; no FE files were touched.
- Native API/UI tally moves from 1,252 dispositioned / 160 open-revalidation to 1,253 / 159 / 1,412.
- Receipt: E:\codex-state\native-api-ui-wordpress-feed-loader-review-20261022T035354Z\review-receipt.json

## Native API/UI WordPress ActivityPub immutable outbox comparison - 2026-10-22

- Revalidated Automattic/wordpress-activitypub@859fad77ce0684d0d94346b03771a2efffbf81ea against the official authored diff. SHA256 C2B44B496DA28892D68C3208DCECC30B434D7AD487E6EB5DCA983689BBB1B9E3 matches the saved digest.
- Native worktree code now creates queue-time Update envelope published/updated values and enqueues a complete Update activity_data snapshot. The worker validates identity before restoring that immutable snapshot. Committed source already limits durable recovery to special Undo/actor Delete work and cancels missing Activities rather than recreating deleted Create work.
- This implementation is uncommitted in the shared source tree. The BE worker, Federator and builder files and related tests are modified; qualification and canonical release are pending. Existing source tests were inspected but not run. No BE/FE source, changelog, synchronization or live node changed in this review.
- WordPress post_date/GMT columns, batch-offset metadata and pre-5.6 row recovery have no direct native Oban counterpart. Disposition: native_outbox_update_envelope_gap_accepted_worktree_unqualified. Owner marker native-api-ui-013 is retained.
- Native API/UI tally moves from 1,253 dispositioned / 159 open-revalidation to 1,254 / 158 / 1,412.
- Receipt: E:\codex-state\native-api-ui-wordpress-outbox-review-20261022T040114Z\review-receipt.json

## Native API/UI XWiki/Mastodon development harness comparison - 2026-10-22

- Revalidated xwiki-contrib/application-activitypub@e82294a08f42c4498be13620a25e0f2f99d8124b against the official authored diff. SHA256 0096FE58FACBE321553E92A5F0CF556079D7889B25A8AE1567CC2766DE56FDBE matches the saved digest.
- The patch adds a local Docker Compose XWiki and stock Mastodon HTTPS harness for XWiki plugin development. Its smoke treats every XWiki actor endpoint status except 500 as healthy, including transport status 000; XWiki actor discovery can remain PENDING while the plumbing check succeeds; actual follow/post/reply flows remain manual. Provisioning suppresses selected failures, prints credentials, and grants elevated test roles. The harness is not a native product API/UI feature.
- Native federation documentation and the wide runner already define four acceptance layers, require actual browser and stream evidence, reject missing/duplicate results and HTTP 5xx, and distinguish measured unsupported behavior from not tested. These shared worktree files are modified and unqualified; this source comparison does not qualify them. No tests were run.
- Disposition: native_xwiki_mastodon_dev_harness_platform_specific_no_direct_port_closed. The XWiki provisioning and permissive smoke contract are not ported; a native XWiki stock-peer adapter would be separate scope. Owner marker native-api-ui-013 is retained.
- Native API/UI tally moves from 1,254 dispositioned / 158 open-revalidation to 1,255 / 157 / 1,412.
- No product source, tests, build, changelog, canonical synchronization, or live node changed in this review.
- Receipt: E:\codex-state\native-api-ui-xwiki-mastodon-harness-review-20261022T040903Z\review-receipt.json

## Native API/UI Discourse user lifecycle and moderation comparison - 2026-10-22

- Revalidated discourse/discourse@f84081dc583013b58429002ea0792a8a89847f1c against the official authored diff. SHA256 27341F364DFE0FD340D900EB4A2EB5EC13A298BA6F820AC28E3B64272A3347D1 matches the retained upstream diff.
- The commit adds timestamp-bound automatic suspension expiry, idempotent expiry history, and Discourse Workflows triggers for trust-level changes, first login, and user moderation events. Native admin API/UI only has reversible activation toggles. User.set_activation closes streams and globally signs out the account, updates relationship counts, and removes follow visibility; existing user-test source expects deactivated accounts to disappear from follower/friend and timeline results. MuteExpireWorker expires mute records only and emits no human moderation events.
- A timer that turns is_active back on would not restore the social graph. The inspected native API/UI has no non-destructive suspension state or matching workflow trigger engine. Do not port Discourse's expiry job or plugin-specific workflow nodes directly; a separate temporary-suspension feature would require its own product/API design.
- Disposition: native_discourse_workflow_suspension_semantics_no_direct_port_closed. Source files are modified in the concurrent worktree and unqualified; tests were not run. Owner marker native-api-ui-013 is retained.
- Native API/UI tally moves from 1,255 dispositioned / 157 open-revalidation to 1,256 / 156 / 1,412.
- No product source, tests, build, changelog, canonical synchronization, or live node changed in this review.
- Receipt: E:\codex-state\native-api-ui-discourse-lifecycle-review-20261022T041636Z\review-receipt.json
## Native API/UI Mastodon status action control comparison - 2026-10-22

- Revalidated mastodon/mastodon@224e68dd39478c79c8308c06eeb1603d36dc8ecf against the retained official authored diff. SHA256 201FEFFB733E7B8A07BB7FCDA79A25998BB2B325A41F1A647E1F44C0035E6CEF matches the ledger.
- The patch introduces a Mastodon redesign icon family and a shared hook for status action labels, state, counters and handlers across status, detail, legacy, notification, navigation and picture-in-picture UI. It does not add a new API or server behavior.
- Native FE action bars retain Unfathomably icons/theme and status-specific reaction, dislike, zap and anonymous interaction flows. Their live controls use native status IDs and counts. The current shared worktree has a native getStatusInteractionPolicy used by both action-bar renderers, but those files are modified and unqualified under concurrent work. Native floating media is a media dock without status-action controls.
- The upstream hook computes disabled values that are not passed by every redesigned action control, including reply, like and bookmark controls. The predicate polarity also is not established by this visual refactor. Do not copy it as a permission contract.
- Disposition: native_status_control_icons_platform_specific_no_direct_port_closed. No direct port; owner marker native-api-ui-013 retained. Source review only; tests were not run. No BE/FE source, changelog, build, canonical synchronization or live node changed.
- Native API/UI tally moves from 1,256 dispositioned / 156 open-revalidation to 1,257 / 155 / 1,412.
- Receipt: E:\codex-state\native-api-ui-mastodon-status-controls-review-20261022T042432Z\review-receipt.json.

## Native API/UI NeoDB verified actor alias identity comparison - 2026-10-22

- Revalidated exact row neodb-social/neodb@a1335c2ed0d65e2c46963eefd262fbae1f3031da against the retained official authored diff. SHA256 5E7E45DC7F84D856D2DA99784F81FF849313813CF90715A475BC8811D6624F93 matches the ledger digest.
- The patch resolves a retired actor URI to a canonical Takahē Identity across Delete/Undo/Follow and client-held account IDs, then merges NeoDB mirrored journal rows to the canonical identity while preserving per-item visibility and reindexing after commit.
- The current native Pleroma.User.ActorAlias work stores a fresh WebFinger-verified acct handle to remote User binding. It does not remap an old ActivityPub actor URI or client-held User ID to a canonical User. Native alsoKnownAs participates in authenticated Move handling; Move migrates follows but leaves the two User identities distinct. These contracts do not support importing Takahē canonical identity and NeoDB journal merging into native account resolution.
- Disposition: native_verified_handle_alias_is_not_actor_uri_canonical_merge_no_direct_port_closed. Owner markers native-api-ui-013 and native-api-ui-076 are retained. Current shared BE alias work is unqualified; no native actor merge is claimed.
- Source comparison only; tests were not run. No product source, tests, changelog, build, FE synchronization or live node changed in this review.
- Native API/UI tally moves from 1,257 dispositioned / 155 open-revalidation to 1,258 / 154 / 1,412.
- Receipt: E:\codex-state\native-api-ui-neodb-alias-review-20261022T043014Z\review-receipt.json.

## Native API/UI Fedify Tombstone dispatch comparison - 2026-10-22

- Revalidated exact row fedify-dev/fedify@159ea47161e400f818718ce7566960277e5379b6 against the retained complete authored diff. SHA256 D6F24F293891D7E8848152FC8DDCB7678A4FB22E5F3847D85D3D6A266192BB76 matches the ledger digest.
- The patch broadens Fedify's object-dispatch callbacks and typed getObject API to carry Tombstones, applies authorization before returning 410, emits the Tombstone for GET and an empty 410 for HEAD, suppresses mismatched typed Tombstones by default with an opt-in passthrough, and warns when an ordinary Tombstone ID differs from the requested canonical URI. FEP-ef61 portable gateway Tombstones continue through the portable proof policy and return 200.
- Native has a database-backed canonical /objects/:uuid endpoint. Its retained Tombstone visibility check and ordinary ActivityPub 410 behavior are already covered by the scoped native owner. No FEP-ef61 portable-object proof gateway or generic object-dispatch/context callback exists in native BE, so the portable-dispatch extension has no native route to port.
- Disposition: native_ordinary_tombstone_410_covered_no_portable_proof_gateway_no_direct_port_closed. Owner markers native-api-ui-013 and native-api-ui-076 are retained. This review does not claim native FEP-ef61 support or make a new HEAD qualification claim.
- Source and test-source comparison only; tests were not run. No product source, tests, changelog, build, FE synchronization or live node changed in this review.
- Native API/UI tally moves from 1,258 dispositioned / 154 open-revalidation to 1,259 / 153 / 1,412.
- Receipt: E:\codex-state\native-api-ui-fedify-tombstone-review-20261022T043227Z\review-receipt.json.


## Native API/UI Fedify nested-promise test fixture revalidation - 2026-10-22

- Revalidated exact row fedify-dev/fedify@82f2b5da957270341c39cb704e2741172086c94f against its saved complete authored diff digest 416e26b8ed16828ccbb15bdd39625e43842a3d136af33a7ea653307038157ec8.
- The patch repairs the Fedify linter test fixture so nested delivery promises are awaited. Current FE test/spec search found no Promise.all cases, and native BE tests contain no ctx.sendActivity linter fixture. No matching native runtime or test rule needs a direct port.
- Closed this exact candidate as foreign_fedify_test_linter_fixture_no_native_runtime_port_closed. Keep the general async completion check in the consolidated browser/backend soak; this closure does not satisfy that separate gate.
- Native API/UI tally moves from 1,259 dispositioned / 153 open-revalidation to 1,260 / 152 / 1,412.
- No product source, test, changelog, build, or live service changed.


## Native API/UI Discourse SelectKit test-helper revalidation - 2026-10-22

- Revalidated exact row discourse/discourse@59a8a50e1ee868d26d7504f172bdf62fd1032ff8 against its saved complete primary diff SHA256 88cf77355bbc7f6aa31a3317505832b6c250577e30c457fe668b6352ac3ee322. The diff changes only Discourse Ruby system-test page-object selection.
- Current FE compose-event modal uses a controlled Select with managed group IDs as option values. It has no asynchronous SelectKit row picker. A targeted search found no dedicated organizer-picker UI test, so this disposition makes no browser-test qualification claim.
- Closed the exact comparison as foreign_discourse_selectkit_test_helper_no_native_async_picker_closed. Keep the built-browser qualification gate separate.
- Native API/UI tally moves from 1,260 dispositioned / 152 open-revalidation to 1,261 / 151 / 1,412.
- No product source, test, changelog, build, or live service changed.

## Native API/UI Discourse mention-notification fixture specificity revalidation - 2026-10-22

- Revalidated exact row discourse/discourse@e55e0489770888b4151bcb9447943014dd454566 against the saved primary diff SHA256 e804aad4909a8516ab5ee8a64c0eb26debefa835c5b967a563abff3ea90b256c. It narrows a Discourse mention-notification lookup by both notification type and the triggering post's topic.
- In canonical test/pleroma/notification_test.exs, the notification persistence case uses an exact activity and user fixture and asserts repeat persistence returns the same notification ID. The direct-mention case passes its exact activity to Notification.create_notifications(activity), then asserts both returned rows carry that activity_id, carry mention type, and belong to the expected recipient IDs. This applies the fixture-identity lesson at the native test boundary; no native runtime patch is warranted.
- Disposition: native_notification_fixture_specificity_applied_test_methodology_closed. This closes only the exact Discourse SHA. The separate native-api-ui-017 Worlds audit-harness readiness issues remain open.
- Native API/UI tally moves from 1,261 dispositioned / 151 open-revalidation to 1,262 / 150 / 1,412.
- Source evidence SHA256: test/pleroma/notification_test.exs 1CEE5A65887B242873D6BBBE595AE854DDD19EB22885F52F16E81F55C465C561. No product source, test, changelog, build, canonical FE synchronization, or live service changed in this review.

## Native API/UI Discourse emoji picker search helper revalidation - 2026-10-22

- Revalidated exact row discourse/discourse@b37bffb0de779eb9f957f0be069fda9378b8c110 against saved primary diff SHA256 73adc881a381ea7105d4770d504c65d90283cc823535b1cc9680f915864e47e6. The diff changes only the Discourse Capybara system-test page object from fill_in to Playwright locator.fill.
- Canonical FE EmojiPickerDropdown delegates its picker/search UI to emoji-mart. The native emoji search unit suite tests result matching; EmojiSelector's UI test checks configured reaction choices, not the picker search input. Native project/event Playwright workflows already await full-value .fill() for their owned text fields. There is no corresponding native Capybara adapter to port.
- Disposition: foreign_discourse_capbybara_emoji_picker_helper_no_native_port_closed. This closes only the exact test-helper comparison. It does not claim browser qualification for the emoji picker or close native-api-ui-017 harness readiness findings.
- Native API/UI tally moves from 1,262 dispositioned / 150 open-revalidation to 1,263 / 149 / 1,412.
- Evidence SHA256: FE emoji-picker-dropdown.tsx 45A61E2B0EC0E56A46C5881CEC5F8F89545A9ADE54C321EB67CD497F21260649; search.test.ts CA8D4AB4205D8D8720C1375CD4C6A3725464692AE91AB791E6770E6FD7E8AA4A; emoji-selector.test.tsx 669CE3136B0A48F8C41894B79B17E71CBA80B6C81C87DA502FD5D5172DD6D19F; project browser CJS 0EF2027E080A7DE7D56EE34EF399F57765FA74D779E650F540016EB726F9A14F; event browser CJS EBCDB8285DAEB0BFB3D06DE0AB92B5D6D4ADAC97C619BC892403B6DFFE784737. No product source, tests, changelog, build, artifact, or live service changed in this review.

## Native API/UI Discourse admin site-text theme-filter helper revalidation - 2026-10-22

- Revalidated exact row discourse/discourse@bb36a20d04a3f28aa05186d4dcd388e87cb1a13c against saved primary diff SHA256 0353f911fd7a77bda28dda6105bb02a33747910e8470c2e14f0e44fd3f3877e4. The patch changes only the Discourse Ruby admin-site-text page object: it checks the selected theme value after the combo-box self-closes instead of clicking the header to collapse it again.
- Canonical FE src and BE lib have no native per-theme site-text editor, theme-filter page, or matching SelectKit component. This is a peer-specific admin test-helper issue, not a native runtime/API behavior.
- Disposition: foreign_discourse_admin_site_text_theme_filter_helper_no_native_port_closed. This closes only the exact SHA; native-api-ui-017 audit-harness readiness findings remain open.
- Native API/UI tally moves from 1,263 dispositioned / 149 open-revalidation to 1,264 / 148 / 1,412.
- No product source, test, changelog, build, FE artifact, or live service changed in this review.

## Native API/UI Discourse bulk group selector methodology revalidation - 2026-10-22

- Revalidated exact row discourse/discourse@685a76229058bfb9a5589675cf22e989ceb6ea56 against saved primary diff SHA256 df2e12f229eb235f337debc476ac3cd408ea4e851ca221c7654aa4b8445c42e1. The patch replaces a modal convenience setter with explicit search and value-based row selection.
- Canonical FE compose-event-modal.tsx exposes a controlled Hosted by select whose options carry the managed group IDs. The native event Playwright driver verifies the requested organizer ID is present in the API response, calls selectOption(eventGroupId), and asserts the select retains that ID. This demonstrates the exact-value selection method in a native workflow. It does not establish bulk topic-assignment parity because group event organizer and topic assignment have different behavior.
- Disposition: native_browser_exact_group_id_selection_already_applied_closed. No foreign SelectKit helper or bulk assignment runtime port is warranted. The closure is limited to this exact testing-methodology comparison; overall browser and release gates remain open.
- Native API/UI tally moves from 1,264 dispositioned / 148 open-revalidation to 1,265 / 147 / 1,412.
- Evidence SHA256: compose-event-modal.tsx C4BF55E33DAEF98DDBCFB080BFF7CC672055FCC7048EE4F85E90243F3DFC2F86; native event browser driver EBCDB8285DAEB0BFB3D06DE0AB92B5D6D4ADAC97C619BC892403B6DFFE784737. No product source, test, changelog, FE artifact, or live service changed in this review.

## Native API/UI Forgejo mutation retry and Mastodon compose route revalidation - 2026-10-22

- Revalidated exact Forgejo row forgejo/forgejo@eb88aa294b79030afb01539a089dd93944acd409 against saved primary diff SHA256 ee3201f1cbc46bfc0c4268cf42ad98d745a33052b4edeb3ee124e97252f24787. It separates each editor insertion into its own bounded toPass assertion, so a later flaky step cannot replay an earlier stateful insertion.
- The current native workflow contract rejects repeated task names. Native event/project drivers perform an action once, then await response/state and assert separately; no toPass wrapper retries a completed multi-action mutation block. This closes only that exact retry-boundary comparison. Harness readiness and consolidated browser qualification remain open.
- Revalidated exact Mastodon row mastodon/mastodon@e5fc481ab6685bf091b6c800b7ccff9e0e78087f against saved primary diff SHA256 e08e47c553aee6b2e7239957ca25bf2ba19752482e284dacb219f1a197acc798. The foreign helper recognizes /publish, /statuses/new, and /deck aliases before returning through browser history. Native features/ui/index.tsx routes /statuses/new to NewStatus; features/new-status/index.tsx opens the COMPOSE modal and redirects to /. There is no standalone /publish or /deck compose page requiring that return-path helper.
- Dispositions: native_browser_mutation_sequences_are_single_shot_closed and native_compose_modal_redirect_contract_has_no_standalone_deck_paths_closed. No bulk retry, route alias, or standalone page was added.
- Native API/UI tally moves from 1,265 dispositioned / 147 open-revalidation to 1,267 / 145 / 1,412.
- Evidence SHA256: FE features/ui/index.tsx D41D59FC7247FF254E0C4795C7DB916A5C093DB9648E1F394A7E446D49FD16EC; FE features/new-status/index.tsx 62DD186D9E044E82CF85A21EBB67CF39F45AD1E8A4A53E0299E260FE853E3ED2; BE native workflow contract 1C4B051C8CDD789415125445A17F2382371D77BCED37C42105EB6002938D4231. No product source, test, changelog, FE artifact, or live service changed in this review.



## Native API/UI Discourse filter-reset workflow revalidation - 2026-10-22

- Revalidated exact Discourse commit dd9b3011331e81130568211ca925fbbb48201417 against the official authored diff. The retrieved diff SHA256 is bef028379d66a86572f78244ff8cfdc1cf25bde1dde171c418906faa5adf95d8, matching the ledger evidence.
- The upstream control stays visible while empty, disables until filters are active, exposes accessible label/title text, avoids duplicate reset controls, and keeps a reset action available in the empty state. Native Worlds search already renders one visible localized reset button, disables it when query/category filters are absent, clears both filter kinds, invalidates outstanding requests before reset, and returns browse-capable searches to unfiltered results. Existing workflow assertions cover empty-state visibility/disabled state, query and category clearing, ignoring late results, and one filtered request plus one browse request.
- Disposition: native_worlds_reset_controls_already_applied_closed. The native search form has no Discourse dropdown-toggle ownership case, so no generic filter component or Discourse label/title behavior was added. Test assertions were reviewed but not run in this source-only pass.
- Evidence SHA256: FE src/features/native-federation/worlds-search-panel.tsx 1DBAF665A67F9A1715488C0044753CD1F9EE85EC52ECD105815F719A2C8DF1CB; FE src/features/native-federation/worlds-search-panel.test.tsx B721623395F5A1733CE086FE80EBF6CA597B36C1F906F7FBCB1BEE0BA19EB85C
FE CHANGELOG.md B591338F25B3D30A5FC9F66C63FEEFC098E4D1B60FADF24634AFF0323EA575D0. No FE source, test, build artifact, changelog, or live node changed in this review; the existing FE changelog entry covers the workflow.
- Native API/UI tally moves from 1,267 dispositioned / 145 open-revalidation to 1,268 / 144 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-filter-reset-review-20261022T052144Z\review-receipt.json

## Native API/UI Discourse private custom-field sort revalidation - 2026-10-22

- Revalidated exact Discourse commit e2f86a44321876bbb9cdad13c362c48d3d77917c against the official authored diff. The retrieved diff SHA256 is 23e7cfc152310074340e205d0cf99164c75f7e63d3a7204f9120db8890b7b4ff, matching the ledger evidence. Discourse restricts group-member sorting on private custom user fields because omitted response values can still leak through row ordering.
- The native /api/v1/groups/:id/memberships route accepts a role filter; its controller does not read sort or custom-field parameters. GroupMembership.members/2 orders by account nickname, and the FE hook sends only the role. The serializer and member UI expose no custom-field sort control. Therefore the private-field ordering oracle has no matching native API/UI surface.
- Disposition: native_group_membership_api_has_no_private_custom_field_sort_surface_closed. No sort option, Discourse custom-field model, or new allowlist was added. Existing test files were not executed during this source review; relevant shared group files are uncommitted.
- Evidence SHA256: BE federated_group_controller.ex 8516B95BA811F2B8A05111B952AE83695F25F5403856678A1913FAEF619C92E7; BE group_membership.ex B2ED7E47B1DA3E52C1D77A6D86DA8FF6C3D846618E4B9A1754E5D041C2F32BDA; BE federated_target_view.ex 606A616A04352A78BFA045E40E896DC13744AA4812E0945124DCEFC8EC443D4B; FE useGroupMembers.ts F56BB733BB66EE52AE7A2521FD50CA293BC6946A1CCAA55DC3383C1DA2960E53; FE group-members.tsx C4C9474F34185A016BEACC67430D05D4EDFCC8A0F4AADDD45E9F949C3B012EAE. No product source, build artifact, changelog or live node changed in this review.
- Native API/UI tally moves from 1,268 dispositioned / 144 open-revalidation to 1,269 / 143 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-private-field-sort-review-20261022T052533Z\review-receipt.json

## Native API/UI Discourse chat transcript attribute-injection revalidation - 2026-10-22

- Revalidated exact Discourse commit 888124f3b315122eb63816dd6c50188728d0150b against the official authored diff. Retrieved diff SHA256 73fadb75cf5b0566632b6da9420b76b7c4ab5ef0fd044a499d3baa8ce07a0528 matches the ledger evidence. Discourse now escapes the channel URL for Markdown and sets the rich editor link through the DOM href property, with a regression for quote-based attribute injection.
- The native chat composer is a textarea and the source tree has no chat-transcript token or ProseMirror reconstruction path. Received chat markup goes through DOMPurify; API markup is parsed into React nodes, and BrowserLink resolves only HTTP/HTTPS and relative URLs, leaving other schemes inert.
- Disposition: native_chat_has_no_transcript_editor_html_interpolation_closed. The reviewed upstream editor interpolation path has no native counterpart, so no rich editor or transcript import was added. Existing safety test source was reviewed but not run; shared chat/markup files are uncommitted.
- Evidence SHA256: FE markup.tsx BE96D14B02D12A4FE00A38AD9D0E237A3A53DFAEBEA0FC8ADAB418FDC464F1E2; FE chat-message-content.tsx D0BC1CA2D1B7D8B6A7F59BDD68CDB4413C25A78DB3335A4CC04EE739FF2B8BE5; FE chat-textarea.tsx 38DDDE8CB8E1AD8C97BEAE9D195AF42D613F39560E56F52DCAE7F3BA841E4C50; FE browser-link.tsx 1AAC159850595323EA64B3A66FD080A0E687F1F2BC19984451442B1149CF936F; FE compare-urls.ts D50E9866C27EE9680DE2AB4AFDB50DD4176CA02B0F526F513AD87B0EE23BB4A5; FE markup-safety.test.tsx 4AA348485EF4FDD48A2997AB895E80D9DE2D54BAEFD593DC5A940BF385F700B4. No product source, test, build artifact, changelog or live node changed in this review.
- Native API/UI tally moves from 1,269 dispositioned / 143 open-revalidation to 1,270 / 142 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-chat-transcript-link-review-20261022T053553Z\review-receipt.json

## Native API/UI Discourse custom flag editability and emoji sequence review - 2026-10-22

- Revalidated Discourse commit 293417c4942bc3810471608a497fe2bbf3060962 against the official diff (SHA256 1cf371bdcab2257352ac75a520947618b2e39548e60b44b82e1b14cc2e9bf79e). Its moderation change adds system metadata to serialized Discourse PostActionType values and replaces a hard-coded numeric system-flag list in the admin UI. The native admin API manages persisted Pleroma.Rule records with string IDs and authorized CRUD routes; the FE rule screen passes those IDs through create, update and delete hooks. The native model has no plugin-registered post-action flag settings or reserved numeric flag-ID range.
- The same upstream diff repairs skin-tone ZWJ emoji replacements in Discourse generated data. The native FE loads Emoji Mart 1.2.1 Twitter set 15. All 870 skin-tone ZWJ catalogue entries use canonical modifier+ZWJ order with no variation selector between the modifier and joiner, including the affected detective, golfing, bouncing-ball and weight-lifting families. The FE unicode mapping derives from that catalogue.
- Disposition: native_rules_have_database_owned_crud_and_emoji_mart_sequences_are_canonical_closed. Neither Discourse failure mode exists in the corresponding native owner, so no product change was needed. Source and test files were reviewed only; no tests were run, and no product source, build artifact, changelog or live node changed in this review.
- Evidence SHA256: BE rule.ex C91DD26FC211C95CCE3B43802597BC78A1586FDC6F2E8ECD651E724A89D876A; BE rule_controller.ex AEA9F07F770C547A78888DAD3957652BAB9FCE742A260650D18F22F7906F12DD; BE router.ex 9BB9F4E13F40CEBACBD4AE22726EA898AD794AC2AC270DD39E1850427E0ACA97; FE rules.tsx 7A72632B38226080180C105657D2064473B94DB41D4CB34981A6F48DF6342785; FE useRules.ts 0568ADBB3D993862F3629EBC3FCEED2B19B8BA3B0F6F1588DBAB5F74AC9C0D1B; FE emoji data.ts 64400C5894BF8591AA4A39F42FB99FD09ADEDA3D025ACB3CCAA5C6742BD0A1C6; FE emoji mapping.ts 1AD882CD41A47A73F9CAAC4562C007CA121F1B05417BD54CB2AA46781787C921; Emoji Mart Twitter set 15 JSON 597978540DCFA9E67FD83284984F8C101D71955D4DBA4E059312B49313C78C4B.
- Native API/UI tally moves from 1,270 dispositioned / 142 open-revalidation to 1,271 / 141 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-custom-flags-review-20261022T053922Z\review-receipt.json

## Native API/UI Discourse inactive signup confirmation review - 2026-10-22

- Revalidated Discourse commit 028d988548c467305acd5d397f5012a799cc6a22 against the exact official diff (SHA256 f45e6824f174fa3eb0919f825c79a0100a2575fa503f2b3b0f0776350dda7651). The change prevents an inactive external signup from following a post-login destination.
- Native external OAuth is an existing-account login flow with token exchange, credential verification and account switching; it has no external signup redirect destination. The native local registration endpoint returns explicit confirmation-pending and approval-pending identifiers without access tokens. The FE keeps pending users on the signup screen with instructions and starts login/onboarding/home navigation only after token receipt and credential verification.
- Disposition: native_inactive_signup_outcomes_prevent_login_and_navigation_closed. The native pending-signup behavior already prevents presenting an inactive account as logged in. Existing ledger evidence records 154 scoped response-workflow cases; no tests were run in this revalidation. No product source, build artifact, changelog or live node changed.
- Evidence SHA256: BE account_controller.ex ED5C2C70DD1CEABB28467EB2942F56C8F92C56D7FA01CAEEEB35178852B89E84; BE account_controller_test.exs 8CDC507464714C64E4DFC181EB3F7253313E970BEE92B18DBE024BC3E1E3991B; FE registration-result.ts 59F020E774CB4C80C2B82E15B38C9F15A04FA32AD52BF64E9195B526B7104FFA; FE registration.ts B3AC99D5FF193528657656C22CBE75B14BD32384390951070D08C53C7657D636; FE registration-form.tsx 60D2DEBD3936BAA3C7F0F61D79CB9C8E37B995448FE61EBC3CC4CEF8CBC46828; FE registration-form.outcome.test.tsx 689BB958D01A4A4BBAC87728AA848B78309D79EDE93B1608372E7B2AEB92091F; FE external-auth.ts A73419ADFE5D492DE911F5E543A66700625554E7264AC9479C99B1D6EEF49CF7.
- Native API/UI tally moves from 1,271 dispositioned / 141 open-revalidation to 1,272 / 140 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-inactive-signup-review-20261022T054322Z\review-receipt.json

## Native API/UI Discourse scheduled publication rollback review - 2026-10-22

- Revalidated Discourse commit 0f0e70998ca46873e96208412ad9edaa3747d9ea against the exact official diff (SHA256 a9e35c87c20758e5c0ba2275915ec91928dc093ef3a6748266a3345ed056dfdd). The reported failure is a rejected topic category change during delayed publication, where the timer must survive validation failure.
- Native scheduled publication has no destination-category reassignment step. Its worker locks the current schedule row and performs the post plus scheduled-row deletion inside one Repo transaction. A failed CommonAPI.post rolls the transaction back. The existing worker regression checks the invalid-publication error, retained schedule and unchanged activity count.
- Disposition: native_scheduled_publication_validation_failure_rolls_back_and_preserves_schedule_closed. The native rollback boundary already preserves the same state; no product edit was needed. The regression test is present but was not executed in this review. Test DB/full release qualification remains open. No product source, build artifact, changelog or live node changed.
- Evidence SHA256: BE scheduled_activity_worker.ex E405984B0FF5FFE8E22565E8CB353AFEEC9EFC0C942B17DB7C35A024FB9F8998; BE scheduled_activity_worker_test.exs 1267CA3C4E9B9497B10AE717C8F9E09DA3D2A0D5A81141DFC605A1C2DC9FD950; BE common_api.ex 2CDC0E60F46B60B89BF1BB0165AA3D3B6A8400DC6BBA88F03EC819488C2F9244.
- Native API/UI tally moves from 1,272 dispositioned / 140 open-revalidation to 1,273 / 139 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-scheduled-publish-review-20261022T054407Z\review-receipt.json

## Native API/UI Discourse Markdown avatar URL review - 2026-10-22

- Revalidated Discourse commit e04b7446e211d601a96ced68b944abe7dd3b9439 against the official diff (SHA256 f3f29582236fff3c7f95c6cee26d2d64ec056671d6b6b31285b3810d17ee151f). The change percent-encodes Unicode and Markdown delimiters in avatar image links emitted by Discourse topic Markdown endpoints.
- The native router has no topic Markdown endpoint or equivalent renderer. Native account JSON routes avatars through MediaProxy, which signs the origin separately and URI-encodes the cosmetic filename segment; existing tests preserve a Unicode origin through the proxy. FE treats the API value as an image URL.
- Disposition: native_avatar_json_uses_proxy_uri_not_markdown_closed. The Markdown interpolation surface is absent; native JSON/media URL serialization already owns this boundary. No product change was needed. Tests were not run in this review; no product source, build artifact, changelog or live node changed.
- Evidence SHA256: BE router.ex 9BB9F4E13F40CEBACBD4AE22726EA898AD794AC2AC270DD39E1850427E0ACA97; BE account_view.ex 929B2E4872A557627961E9A69B89D3C67D536C8B57DD9132734CA557B2D2F802; BE media_proxy.ex FA97429EF04C0F9BED4426D51658BD369FA3D41D7916CA5B9FA4576148C956C5; BE media_proxy_test.exs B8FAC33C1307F11C477673C435A3D7D6A4C68561E987EF9637A7A59D1E4C3333.
- Native API/UI tally moves from 1,273 dispositioned / 139 open-revalidation to 1,274 / 138 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-markdown-avatar-review-20261022T054528Z\review-receipt.json

## Native API/UI Discourse service contract defaults review - 2026-10-22

- Revalidated Discourse commit 875b2a384d17fb3d09f5ffc4cdd22c49a7b6607d against the official diff (SHA256 ac220b94a597a46aef6b73a3801ca073bf8e8695487d803a03b0f4e448cf56cd). It recursively merges model defaults and request params inside Discourse's Ruby service-contract layer and documents that behavior.
- Native BE has no peer Service::Base/ContractStep/default_values_from layer. Endpoint writes validate the endpoint fields explicitly through Ecto changesets. ConfigDB separately performs tested nested Keyword merges for runtime configuration; this is not a generic service-object contract.
- Disposition: native_service_contract_default_merge_has_no_peer_contract_layer_closed. No matching native contract owner or request defect was identified, so no generic API merge behavior was added. No product source, tests, build artifact, changelog or live node changed in this review.
- Evidence SHA256: BE config_db.ex EC63DEF259227F9C70FBA53D8697F7DC113AF79BD5C924667208AB851D438C4D; BE config_db_test.exs 91BC45D2F491C320CB7646984DE0A8FC1E6284B6CF82A4B973F2DCC4A4F6F1E1.
- Native API/UI tally moves from 1,274 dispositioned / 138 open-revalidation to 1,275 / 137 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-service-contract-review-20261022T054823Z\review-receipt.json

## Native API/UI Discourse scheduled operation selector revalidation - 2026-10-22

- Revalidated exact Discourse commit 0d59d37189913b2d7b742dbe3b7360119ec2cffd against its official authored diff (SHA256 45787c842c387c2d977365aac02e4ca1ed1cbfd05fe2b81d1f75d7766bafb3ed). The patch restricts public topic-timer requests to externally settable types so an internal clear_slow_mode operation cannot be selected.
- Native /api/v1/scheduled_statuses/:id updates are owner-scoped reschedules. The OpenAPI body and ScheduledActivity.update_changeset/2 accept only scheduled_at; the typed update projection drops post params, owner changes, and operation labels. The scheduled activity schema has no timer-operation field.
- Existing scoped regressions attempt public status_type, operation, params, and user_id injection and assert the stored owner and original post params remain unchanged with one queued job. Source was reviewed but tests were not run in this pass.
- Disposition: native_scheduled_status_api_exposes_no_operation_selector_closed. The native API has no public selector for internal timer operations, so this specific upstream issue needs no code port. The broader route, clock-dispatch, quota-concurrency, and full HA release qualifications recorded earlier remain separate and open.
- Evidence SHA256: BE router.ex 9BB9F4E13F40CEBACBD4AE22726EA898AD794AC2AC270DD39E1850427E0ACA97; scheduled_activity_controller.ex 83F745EABEFFD07B5C2EA900586E45740DD3E772BE46E268E44997A54673C76F; scheduled_activity.ex 72B7E1B19A5F6CA1EB31760727611036BE60C3A4F5EB603C43E19C8B3C89ACD1; scheduled_activity_operation.ex 785D2092D79880331A7F7FA18CE7BE6544BE52B2CAA2BB0633B062455FBD5B8E; scheduled_operation_boundary_test.exs F064725C894D08F8AC89C5DDB55A41960B031E2632566882A6BB11F21C4385C8; scheduled_activity_lookup_integrity_test.exs 4A96394EC3C146FF1201FB148E889B67581308481260BC85D6D17B3CBD4E2931. No product source, test, build artifact, changelog, or live node changed in this review.
- Native API/UI tally moves from 1,275 dispositioned / 137 open-revalidation to 1,276 / 136 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-scheduled-operation-selector-review-20261022T055322Z\review-receipt.json

## Native API/UI Pixelfed hashtag pagination fixture ordering review - 2026-10-22

- Revalidated exact pixelfed/pixelfed commit 4420e5b8030434d490fae692437b5eb258342598 against the authored diff SHA256 6c7bc70358c00af7947cff159fac35961e7522373f5fb713dc3b47053bbf2502. The change only corrects a PHP test fixture to set timestamps on the StatusHashtag join row actually sorted by the Pixelfed discover feed.
- Native exposes an activity hashtag timeline and tag lookup/follow APIs, not the Pixelfed discover endpoint or StatusHashtag join-row clock. Native timeline pagination uses Activity.id cursors. Its existing HashtagCursorContractTest checks adjacent min/max/since pages, overlap de-duplication, and that rebuilding hashtag-object memberships in reverse order cannot change page order.
- Disposition: native_hashtag_timeline_activity_id_cursor_no_pixelfed_join_timestamp_port_closed. The peer's fixture-only join-row timestamp correction has no matching native sort key; no runtime or test change was selected. Current test sources were reviewed but not run in this pass. The status does not claim native discovery parity or release qualification.
- Evidence SHA256: BE timeline_controller.ex 575493093D0D3CBDD679677930EA07B51F0DDB202F7D50CA091D0E65657187F9; activity_pub.ex C31D765D8F7D749F58A7B0BB85B6A7E2FDD39D0C9C03B4C95D3765B7813C37F1; pagination.ex 310103EECFF674F49BF6B137BFEDA2A58545DB392539EF530D7C70EE137EDD10; hashtag.ex 67B945705843058B5C1C74CE1A7D33D0BD0DEE50E1DF70DA6697412B580292EE; tag_controller.ex EAD764D1BC16320F23E439430EDDBBD4118C0ABF668E595AF1C835C7EDD9BCB4; hashtag_cursor_contract_test.exs F9E9B3F43877A14DECAAC4A41FDA00C0A65F3B0034C33E456CED3895E2C23020; timeline_controller_test.exs 8D19E0B645A818ED9609866050AE7B1012F232157D0DF970C09547D2D8A7F8D1; search_controller_test.exs 016E68709569AEAED921A91B3612666144D4503AB0C7FA4C58B80A4FA78E0338. No product source, test, build artifact, changelog, or live node changed in this review.
- Native API/UI tally moves from 1,276 dispositioned / 136 open-revalidation to 1,277 / 135 / 1,412.
- Receipt: E:\codex-state\native-api-ui-pixelfed-hashtag-pagination-review-20261022\review-receipt.json

## Native API/UI Mitra empty-profile test comparison - 2026-10-22

- Revalidated exact silverpill/mitra commit 839afa8ae76a925a94f0feed206c48eeb50186b9 against the Codeberg patch SHA256 00e845c66b65e63a2082d9c725428fdeb4dd1fec63ffe21fc5cd0333a7c15ef0. The patch changes only test fixtures/assertions: a local empty profile and a remote profile with a post are excluded, while an empty remote profile is selected.
- Native remote actor cleanup explicitly selects remote users only and rechecks current ownership before stripping cached presentation. Existing source regressions cover a stored remote post retaining its author, an empty remote profile becoming a cleanup candidate, local/malformed inputs failing closed, and an actor becoming local after selection.
- Disposition: native_remote_post_retention_test_assertions_already_covered_closed. This closes only the test-only comparison in row 839afa8ae76a925a94f0feed206c48eeb50186b9. The sibling runtime change silverpill/mitra@36617bff64cf1eda63a4e2fcc5d875e68e65eb8b remains qualification-open for full retention assessment, migrations, release and HA delivery. Existing tests were source-reviewed but not run in this pass.
- Evidence SHA256: BE remote_post_cleanup_worker.ex A67C880CA2B9D36AA21DE86DC925C6B1DED28DF778ECA720FAFEA93DBEB4B7C6; remote_actor_retention.ex C3963D9DFBC06AAF0C68DEDD39158C005954A4CB333ECE13B5CEEC7B156DB6C6; remote_actor_retention_test.exs CBF0A59ED998A832D600169D82B3C53ECEB3EA07A3CE3B0A3E824F24F9C78D1D. No product source, test, build artifact, changelog, or live node changed in this review.
- Native API/UI tally moves from 1,277 dispositioned / 135 open-revalidation to 1,278 / 134 / 1,412.
- Receipt: E:\codex-state\native-api-ui-mitra-find-empty-profiles-review-20261022\review-receipt.json

## Native API/UI WordPress ActivityPub inspector transition comparison - 2026-10-22

- Revalidated exact Automattic/wordpress-activitypub commit 4678673fa79e56132c84ea61abec72e777e9b942 against the retained primary patch digest 3c086559f4e5e6dcd3a6463e51ee2f542892b52404737da9f33c1a03f9db94ee. The reviewed source sections concern opening a WordPress editor inspector without its view transition; generated build sections remain excluded from the source-level comparison.
- Canonical FE contains no ViewTransition/startViewTransition API or Gutenberg inspector component. Native search selection changes route/filter state, and status detail is a dedicated route. The only related selection preview found is the report modal's selected-status summary; it does not open an inspector over a selected-record list or inherit a list resize transition.
- Disposition: native_detail_routes_have_no_gutenberg_inspector_transition_surface_closed. No native transition was disabled and no inspector or WordPress core-data state was added. This closes the exact inspector-transition comparison only. Existing tests/source were reviewed but not run; no product source, test, build artifact, changelog, or live node changed.
- Evidence SHA256: FE features/ui/index.tsx D41D59FC7247FF254E0C4795C7DB916A5C093DB9648E1F394A7E446D49FD16EC; features/explore/index.tsx 410EABBD457EC166765CEB21B5C6B6BC147CFD7024175DE88BD498CDBE88D56E; features/status/components/detailed-status.tsx F883F6D7F3720BF6269BC38DE372F8DC7065F52762529E35C004C5F3DCE3E2D0.
- Native API/UI tally moves from 1,278 dispositioned / 134 open-revalidation to 1,279 / 133 / 1,412.
- Receipt: E:\codex-state\native-api-ui-wordpress-inspector-transition-review-20261022\review-receipt.json

## Native API/UI Gancio geocoding test isolation revalidation - 2026-10-22

- Revalidated exact les/gancio@d201a05368fd48fd2672edf4f331cf68073315f9 using the official Framagit REST commit diff (SHA256 dbb63d2fbcd3072708b679bf3141d96dc6066f85ee5a009ed835520d4bbb36c2). The change is limited to tests/unit/Geocode.test.ts: it replaces the e2e fetch helper with mocked ofetch and an empty response; no runtime code changes.
- Current native test/pleroma/geospatial_nominatim_boundary_test.exs (SHA256 2bb271a23672b2e1ccdeb4f18a859c32438b2908f9a97d6fa80ee6d47c290502) explicitly says it does not contact public Nominatim. It sets https://geo-070.example, has 15 Nominatim call sites paired with 15 Tesla.Mock.mock sites, and contains no public Nominatim URL.
- Disposition: native_geospatial_test_isolation_already_covered_closed. This closes the exact upstream test-isolation comparison; the broader geospatial runtime/type/release qualification remains pending. Test source was reviewed but tests were not run in this pass. The historical 24-case qualification is not claimed as a current run. No application source, product changelog, build artifact, or live node changed.
- Native API/UI tally moves from 1,279 dispositioned / 133 open-revalidation to 1,280 / 132 / 1,412.
- Receipt: E:\codex-state\native-api-ui-gancio-geocode-test-isolation-review-20261022T061309Z\review-receipt.json.

## Native API/UI BookWyrm admin duplicate-test comparison - 2026-10-22

- Revalidated exact bookwyrm-social/bookwyrm@2e3c0c96cb73915f69b851f078500c44bb4832df against retained complete primary diff SHA256 b3e168a1df7d129090522e650aebae5a990f2bd6d88152496b3f2d6a424cf74a. All three changed paths are under BookWyrm admin tests; the commit adds or reorganizes tests for duplicate and manual-merge views and changes no runtime source.
- Current native FE source src/features/admin/components/book-library-quality.tsx (SHA256 432d8db55eef4fb5e37b0d20f6cdafc5fea30df9de6eedf6671dabf01af93431) declares a read-only quality screen that does not merge books, change reading state or publish activity. It bounds duplicate candidates to the same reader within the scanned batch. Its current test file (SHA256 9287eff2599ddc56a3bb15383264728aea6baf09e96d23c7621c01d815d9618d) covers feature gating, bounded duplicates and retry behavior.
- Disposition: native_peer_duplicate_admin_test_additions_no_merge_surface_closed. This closes only the peer test-organization comparison. The broader native read-only quality feature release qualification remains pending. Current test sources were inspected but tests were not run in this review; the historical 38-case qualification is not claimed as a current run. No product source, changelog, build artifact, or live node changed.
- Native API/UI tally moves from 1,280 dispositioned / 132 open-revalidation to 1,281 / 131 / 1,412.
- Receipt: E:\codex-state\native-api-ui-bookwyrm-duplicate-admin-test-review-20261022T061744Z\review-receipt.json.

## Native API/UI Forgejo OIDC fixture-cache scope revalidation - 2026-10-22

- Revalidated exact forgejo/forgejo@e0d8002951ba808b2076bc4cb7fa06bf3ea8a97b against the retained complete primary diff SHA256 9a95f3a1d8cb7a181d73675c78867b227cb8843844f72b77cd99fd42249aa557. It changes only services/auth/method/authorized_integration_test.go, assigning each test a unique issuer namespace for OIDC discovery and signing-key fixture endpoints.
- Current-source search found no openid, oidc, authorized-integration, OIDC discovery or JWKS owner in BE lib/test/mix.exs/mix.lock or FE src. No matching local external OIDC relying-party discovery/cache path was found. This does not assess the separate local OAuth API.
- Disposition: native_no_external_oidc_discovery_cache_owner_closed. This closes only the exact Forgejo test-fixture comparison. Test source was reviewed but not run; no product source, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,281 dispositioned / 131 open-revalidation to 1,282 / 130 / 1,412.
- Receipt: E:\codex-state\native-api-ui-forgejo-oidc-fixture-scope-review-20261022T061919Z\review-receipt.json.
## Native API/UI Gancio peer test contract revalidation - 2026-10-22

- Revalidated exact les/gancio commit e91646cea00c3a2e8a6b08b39973eb69bb5ddff8 from the official Framagit REST commit-diff endpoint. The retained structured response has five changed paths, all under tests or fixtures; SHA256 07ADADE66CDE0CDBA635790B6886E3CC5D4E6C7F61368E1583A1A1764B6A2CB3. The upstream handler result shape is a Gancio internal API and does not change federation wire behavior.
- Current native contracts bind Create, Update, Delete, Follow and Undo payload actors to the verified signing key owner; reject same-host actor/object-author mismatches; preserve ordinary public federation from unfollowed peers; and protect repeated Like, Follow and Delete state. A separate local FEP-8b32 proof test suite covers named key selection and explicit assertion delegation. Evidence source/test files are listed in the receipt.
- Disposition: native_gancio_test_contracts_covered_scoped_closed_release_qualification_pending. This closes the exact peer test/API comparison only. The native 110-case focused qualification recorded on Oct 5 is historical evidence, not a current test run. No test, source, build, changelog or live node changed in this revalidation; consolidated release qualification remains pending.
- Native API/UI tally moves from 1,282 dispositioned / 130 open-revalidation to 1,283 / 129 / 1,412.
- Receipt: E:\codex-state\native-api-ui-gancio-action-test-contract-review-20261022\review-receipt.json
## Native API/UI WordPress original-post link assertion revalidation - 2026-10-22

- Revalidated exact Automattic/wordpress-activitypub commit d9b88624579d761d2a7348ed3dd2f0f89f8657a6 against the retained complete official patch SHA256 B9915C7FE54F6390C44F8896C8E0C5BF93BCEAC106964EE16F15578CCB7B57D5. Authored source removes a fake router wrapper, uses the WordPress route package directly, and replaces an optional/vacuous original-post-link assertion with required href, target and safe-rel checks. Generated bundles are excluded from the authored comparison.
- Native FE has no WordPress route shim or @wordpress/route import. DetailedStatus renders the canonical status URL as a real timestamp anchor. Its focused test requires that anchor under MemoryRouter and checks exact href, target blank and noopener for both a path and a query/fragment URL. A separate React Router history contract verifies a real Link updates navigation.
- Disposition: native_original_post_link_contract_already_covered_scoped_closed_release_qualification_pending. This closes the exact router-wrapper and required-link comparison only. Current test sources were inspected but tests and browser audits were not run in this review; release/browser qualification remains pending. No product source, build, changelog or live node changed.
- Native API/UI tally moves from 1,283 dispositioned / 129 open-revalidation to 1,284 / 128 / 1,412.
- Receipt: E:\codex-state\native-api-ui-wordpress-link-contract-revalidation-20261022\review-receipt.json
## Native API/UI WordPress snackbar and mobile drawer comparison - 2026-10-22

- Revalidated exact Automattic/wordpress-activitypub commit 7e7ae88c502e8bea384b810c9b5c38662ff4b618 against retained complete official patch SHA256 E00AD92064DFAE074B4D7724DD56B38FD09A58DF6A1DA91896D3BB3015DC0908. Authored changes remove a duplicate SnackbarList owner and replace a WordPress animated mobile drawer/backdrop with CSS visibility and reduced-motion transitions; generated bundles were not used as authored-source evidence.
- Native FE has one runtime Toaster mount. Its mobile sidebar is a modal with focus entry/containment/return, Escape/backdrop dismissal, closed controls removed from the document, and a desktop-breakpoint close. It has no drawer animation, so there is no reduced-motion transition contract to port.
- Disposition: native_toaster_and_modal_sidebar_contracts_covered_scoped_closed_release_pending. This closes only the exact notice-owner and mobile-sidebar comparison. Current FE tests were inspected but not executed; no product source, test, build, changelog or live node changed. Full FE release/browser qualification remains pending.
- Native API/UI tally moves from 1,284 dispositioned / 128 open-revalidation to 1,285 / 127 / 1,412.
- Receipt: E:\codex-state\native-api-ui-wordpress-snackbar-drawer-revalidation-20261022\review-receipt.json

## Native API/UI Discourse worker timeout telemetry revalidation - 2026-10-22

- Revalidated exact discourse/discourse@299097c5b3f49b08c83b89df76f30a60a6e37316 against official patch SHA256 ed0b636ef6aef1efdc035b8c4196d21e75f257261dce11ef4f790d1df7666934. It adds a continue-on-error web_worker_timeout event beside Pitchfork timeout logging. Native Pleroma.JobQueueMonitor observes Oban :exception, identifies Oban.TimeoutError, emits [:pleroma, :oban, :job, :timeout], and sends bounded privacy-safe labels without activity content.
- The native health endpoint counts the selected Repo pools across local partitions, excludes ownership proxies, and fails closed on probe/capacity errors. Pinned Oban 2.24.1 documents timeout errors through :exception metadata. Regression sources cover timeout metadata privacy and node-local health capacity, but were not run.
- Disposition: native_oban_timeout_telemetry_node_local_health_scoped_closed_release_qualification_pending. This closes the exact comparison only; consolidated BE/FE release qualification remains pending. No product source, tests, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,285 dispositioned / 127 open-revalidation to 1,286 / 126 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-worker-timeout-review-20261022\review-receipt.json

## Native API/UI Discourse deleted-content scope revalidation - 2026-10-22

- Revalidated discourse/discourse@8b6dbba12ddee4663a4ec5f3065f88e336d80b13 against the official patch SHA256 61fb090255cfab2327eca6c77a0b60053aa507890e9d28dfdd739105208c2b2c. It limits deleted-content lookup to reviewable index/show, and scopes perform to a fresh reviewable lookup; regressions protect removed likes and deleted-topic claim cleanup.
- Native BE has no matching Reviewable queue, claim action or in-place status undelete route. Its status DELETE is an authorized API operation; ActivityPub Delete replaces the object body with a Tombstone and removes related activity rows, while Undo is a separate activity mutation. No equivalent deleted-content query scope surrounds a moderation mutation, so this specific bug has no native port.
- Disposition: native_tombstone_undo_lifecycle_has_no_reviewable_claim_or_restore_port_closed. This closes only the exact Discourse review-action comparison; no broader moderation or federation claim is made. Source/tests were inspected but not run. No product source, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,286 dispositioned / 126 open-revalidation to 1,287 / 125 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-deleted-review-scope-20261022\review-receipt.json


## Native API/UI Fedify compatible gateway key owner comparison - 2026-10-22

- Revalidated exact fedify-dev/fedify@2da0aa84342294660d032cb1ae6e6a1efed6222e against the retained complete official patch SHA256 e9597676d22836cf43a1c7ce421068368cc534b6ceedfd39d4789d76850df313. Its runtime change accepts a gateway key owner represented by a compatible portable actor ID; tests cover that actor and continue rejecting an unrelated gateway actor.
- Native BE only implements ordinary HTTP actor-key ownership on this path: an explicit publicKey.owner must exactly equal actor.id. Native identity documentation excludes FEP-ef61 portable identity trust, and no portable gateway-controller proof or portable inbox route exists. There is no direct native port for this isolated compatibility change; loosening ordinary HTTP owner equality would weaken actor/key identity binding.
- Disposition: native_fep_ef61_gateway_identity_not_implemented_no_direct_port_closed. This closes the exact gateway-key comparison only and makes no FEP-ef61 support claim. Source was inspected but no test was run. No product source, test, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,287 dispositioned / 125 open-revalidation to 1,288 / 124 / 1,412.
- Receipt: E:\codex-state\native-api-ui-fedify-compatible-gateway-key-owner-review-20261022T065805Z\review-receipt.json


## Native API/UI Discourse workflow topic-tag action comparison - 2026-10-22

- Revalidated discourse/discourse@c38c82309880eaeeefdd7a0f86a24119ef4018c1 against the retained complete official patch SHA256 c174e0a7574fc34f041de3548bc50d5c6fe51d3b0d5079177ef14fac43616b3b. It adds Discourse Workflows topic-tags v2 modify/replace modes and stages tag assignment so the workflow node can reject unapplied names before the topic mutation.
- Native BE world-object lifecycle state is not a Discourse topic-tag workflow action. Native FE world workflows manage saved links and annotations; the GroupTagListItem owner changes one group-topic visibility or pin value at a time. The upstream workflow plugin and topic-tag node have no matching native route or direct port.
- Disposition: native_discourse_workflow_topic_tag_action_no_direct_port_closed. This closes the exact workflow-node comparison only. Native workflow state and group-topic controls were not changed. No test was run; no product source, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,288 dispositioned / 124 open-revalidation to 1,289 / 123 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-workflow-topic-tags-review-20261022T070116Z\review-receipt.json


## Native API/UI Discourse topic-move authorization comparison - 2026-10-22

- Revalidated discourse/discourse@7796f96049848d6ebc3c35d16c1df0780356af5a against retained complete official patch SHA256 030a3fc8570a528eb15e8b7f16415336065131d1999795b77076205772049e9b. The guard requires topic-level edit authorization when a posts update changes the parent topic category, so a child wiki editor cannot move a restricted topic.
- Native PUT /api/v1/statuses/:id only updates an author's own status and has no category move field. Native authored World-object updates bind Create and stored-object authors to the same user and reject audience changes; local group updates require manager rights and modify group profile or vote settings, not a topic's parent category. The specific parent-topic move path is absent.
- Disposition: native_status_edits_have_no_topic_category_move_route_no_port_closed. This closes only the exact Discourse posts/category comparison. It is not a broad authorization review. No test was run; no product source, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,289 dispositioned / 123 open-revalidation to 1,290 / 122 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-topic-move-authorization-review-20261022T070308Z\review-receipt.json


## Native API/UI Discourse image optimizer sandbox comparison - 2026-10-22

- Revalidated discourse/discourse@5999b62c516770dc32ac60f9aa9a63a81d0a7ed9 against retained complete patch SHA256 4d361b296f75573793f34a3b2e278cb859d4f037ed5291d72600e05cddd68600. It uses constrained PNG/JPEG optimizer commands and commits only successful, nonempty, smaller same-directory output.
- Native configured upload Mogrify transformations already pass through MediaTransform, MediaCommand and AtomicMediaFile. The path uses shell-free argument vectors, a no-network read-only codec sandbox with filtered environment, process/output bounds, ImageMagick resource limits, private same-filesystem staging, nonempty-output validation and atomic replacement. Failures preserve the original. Mogrify transformations are not a size-optimizer; their intentionally larger output remains permitted, and AtomicMediaFile exposes an only_smaller option for optimizer-specific callers.
- Disposition: native_upload_media_transform_sandbox_atomic_path_already_present_scoped_closed. This closes the subprocess isolation and input-preservation comparison only; it does not claim identical PNG/JPEG optimization behavior. Existing regression sources were inspected but not run. No product source, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,290 dispositioned / 122 open-revalidation to 1,291 / 121 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-image-optimizer-sandbox-review-20261022T070511Z\review-receipt.json


## Native API/UI Discourse category upload security comparison - 2026-10-22

- Revalidated discourse/discourse@98f1c021d0e956cded5239a5d8a6afe2b9e1b7e7 against complete official patch SHA256 e7d60e9bf4891dce8a60932e5f7a09d2c8579fe7c2c830897781ab1bd92c27d3. It queues category-restriction upload security backfill and reconciles references on active and deleted posts.
- Native uploaded media is explicitly public by possession of its URL. Documentation states that post audience changes and media proxying do not grant viewer authorization or revoke an existing URL; native BE has no category-scoped upload access control to update. Its attachment cleanup iterates every delete with Enum.reduce and retains failures for retry; the remaining Enum.any? is a pure alias lookup, not a side-effect loop.
- Disposition: native_media_public_by_possession_no_category_revocation_port_closed. This closes the category-upload access-control comparison only. No secure-media or retroactive-revocation guarantee is claimed. No test was run; no product source, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,291 dispositioned / 121 open-revalidation to 1,292 / 120 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-category-upload-visibility-review-20261022T070631Z\review-receipt.json


## Native API/UI Discourse AI artifact and key-value parent-policy comparison - 2026-10-22

- Revalidated discourse/discourse@1aaea57e757aa86968787a358ed82e2fb7414341 against complete official patch SHA256 b948d9fbc98b32e3d0291d1db9c59d1ca4715f9f9cc491db99346f097b2a3db0. It applies shared AI feature/security gates and current parent-post visibility to both artifact and key-value reads.
- No native AI artifact or artifact-KV route exists. Native Worlds surfaces have separate parent policies: Create-backed objects use current Visibility.visible_for_user?; direct resources require validated public/discoverable data and public-only anonymous refetch; route previews check the current status audience; public workspace-state views require a visible account and public rows. The prior derived-media repair stays scoped and does not imply an AI artifact route or broad public bypass.
- Disposition: native_world_resource_parent_policy_compared_no_ai_artifact_kv_port_closed. This closes the exact AI artifact/KV comparison after checking the analogous Worlds admission paths. No shared AI policy has a native owner to port. No test was run; no product source, changelog, build artifact or live node changed.
- Native API/UI tally moves from 1,292 dispositioned / 120 open-revalidation to 1,293 / 119 / 1,412.
- Receipt: E:\codex-state\native-api-ui-discourse-artifact-kv-parent-policy-review-20261022T070801Z\review-receipt.json



## Native API/UI Discourse anonymous site-payload comparison - 2026-10-22

- Revalidated discourse/discourse@67c4c3c5315ae520157517e105459b0e191b0954 against the official commit diff SHA256 5575fdb46f66315138fd398fa7b2a8b04f9dc7951b4b5831ea17cc0c7ec15384. The upstream change invalidates anonymous `/site.json` after public sidebar privacy transitions; native BE has no `/site.json` or sidebar-section owner, so that behavior has no direct route to port.
- The comparison found an adjacent native privacy gap: verified URL aliases resolved their canonical target with `Object.get_cached_by_ap_id/1`, while cache eviction across BE peers is best-effort. A missed eviction could leave a stale public object snapshot available during alias resolution. Changed the alias lookup to `Object.get_by_ap_id/1`, so the following visibility/resource checks receive the current stored row. This is not claimed as a sidebar-cache implementation.
- Disposition: `native_site_json_route_absent_alias_audience_read_implemented_qualification_pending`. The exact row remains open until source qualification and release rollout; the Native API/UI tally remains 1,293 dispositioned / 119 open-revalidation / 1,412 total. No test, build, deployment or live-node change was made in this review; 24 shared Node processes remain active.
- Receipt: `E:\codex-state\native-api-ui-discourse-site-json-alias-fresh-read-20261022T071553Z\review-receipt.json`.



## Correction - Native API/UI Discourse anonymous site-payload candidate - 2026-10-22

- The prior continuation entry above incorrectly treated this as one of the 119 open rows. The exact 1,412-row owner snapshot `E:\codex-state\unfathomably-matrix-tiered-20261002\ledger-native-api-ui-3727.csv` (SHA256 `88707D2862497E88E8584002271A540DBCC4719C10511D1BAD337C6E801568B8`) already records discourse/discourse@67c4c3c5315ae520157517e105459b0e191b0954 as `native_public_payload_privacy_durable_repair_qualified_deployed_closed`. Its native3158 evidence documents durable transaction-bound repair and B-then-A rollout. The underlying 2026-10-01 ledger had a stale pending disposition; it is now synchronized to that prior closure. The 1,293/119 tally does not change because this row was already closed in its owner view.
- The `ObjectUrlAlias.get_fresh_object/1` current-row lookup added in this continuation is an adjacent native hardening discovered while reviewing the source; it is not needed to claim the upstream sidebar-cache candidate closed. That follow-up is untested and undeployed and does not change the candidate tally.



## Final correction - Native API/UI Discourse site-payload row - 2026-10-22

- The preceding owner-snapshot correction was incorrect. The existing `Native API/UI snapshot drift - 2026-10-21` section says the 3,712 and 3,727 files are historical, records 200 disposition differences, and explicitly says not to copy their disposition columns. The 3,727 progress file's claimed SHA256 does not match the saved snapshot. Its native3158 evidence also says the exact Discourse 67c4 primary owner pair was not rereviewed.
- Restored the underlying CSV row to `native_site_json_route_absent_alias_audience_read_implemented_qualification_pending`. The upstream route itself has no native `/site.json` owner; the current source comparison found the adjacent URL-alias cache read and changed it to use `Object.get_by_ap_id/1`. That follow-up remains unqualified. Keep this row open until current-source qualification; the current tally remains 1,293 dispositioned / 119 open-revalidation / 1,412 total.



## Native API/UI Forgejo milestone and project icon comparison - 2026-10-22

- Revalidated exact go-gitea/gitea@8d4835bb8f54f837e9879fb270bc32e82cc3825c against retained complete primary diff SHA256 F57C7D64D79E0FBDDC98118481EF925812C71B47AF0739EDC4F8AC9FFBA91AFA. The three changed paths are server templates; closed issue glyphs change from a generic check to `octicon-issue-closed`, and time/history/date metadata glyph names and sizes are made consistent.
- Native FE's ForgeFed issue board conveys lifecycle with explicit Open/In progress/Closed text lanes and ticket status text. Archived and Work in progress flags are visible labels with precedence over stale wire values. The only milestone control is a literal Open milestone link; native FE does not render Forgejo-style milestone counts, close dates or Octicon cards. Focused source assertions already cover closed-state precedence and archived/WIP labels; test sources were inspected but not run.
- Disposition: `native_forgefed_issue_lifecycle_text_labels_no_icon_port_closed`. This closes only the exact icon/presentation comparison. It does not claim repository-hosting or full Forgejo milestone parity. No FE/BE source, changelog, build, deployment or live state changed.
- Native API/UI tally moves from 1,293 dispositioned / 119 open-revalidation to 1,294 / 118 / 1,412.
- Receipt: `E:\codex-state\native-api-ui-forgejo-milestone-icon-semantics-20261022T072833Z\review-receipt.json`.

## Native API/UI revalidation: Funkwhale input affix source pin (2026-10-22)

- Rechecked exact funkwhale/funkwhale@6a7835ff6b848d99fb69f0cdb7e99d2a89029bff. The retained native-084 input.tsx source hash still matches the canonical FE file, but useInputAdornmentPadding.ts and input.test.tsx have changed since the saved qualification manifest.
- The previous eight real-browser measurements and scoped-test receipt do not qualify the current helper/test pair. Keep disposition native_input_affix_geometry_qualification_open until the current source pair is qualified and included in the FE release.
- This recheck makes no closure: the last reconciled Native API/UI tally remains 1,294 dispositioned / 118 open-revalidation / 1,412 total. No test, build, deployment or live-node change was made; 24 shared Node processes remain active.

## Native API/UI revalidation: Discourse event-text source pins (2026-10-22)

- Rechecked exact discourse/discourse@995155b8c53985ba90f573f98291c0e43bb90b7f against the retained native2468 qualification manifest. The 93-case result covers 13 pinned runtime/test files, but five current hashes differ: Nostr bridge, feed view, status view, user email, and event-text delivery tests. The event-text module and projection tests still match their prior pins. The BE changelog documentation pins also changed after the saved release receipt.
- The current output and delivery-test source set therefore needs requalification before this exact event-summary comparison can close. Retain disposition typed_event_text_fallback_implemented_qualification_pending.
- No count change: the latest reconciled Native API/UI tally remains 1,294 dispositioned / 118 open-revalidation / 1,412 total. No current test, build, deployment or live-node change was made; the shared Node workload remains at 24 processes.

## Native API/UI revalidation: Forgejo settings no-op owner (2026-10-22)

- The exact Forgejo patch SHA256 85cd0681149c4d10e09756e64543750f1812a1e703baa3af93c42bf02e20c7b4 changes only diff-view preference persistence: skip an unchanged value and log write errors instead of failing the page.
- Native ApplicationSettings already implements current-row merge, row locking, no-op write avoidance and cache invalidation. Its saved source pins do not match the current user.ex, application_settings.ex or settings-controller test. The current cross-node qualification test is untracked and has no passing current receipt.
- Retain disposition native_settings_coherence_noop_qualification_pending until current-source/concurrent qualification and release. This recheck does not change the 1,294 / 118 / 1,412 tally; no test, build, deployment or live-node change was made.

## Native API/UI exact no-port closure: Forgejo package Content-Length (2026-10-22)

- Revalidated forgejo/forgejo@5175a75f49bf83790981bf20d4da391f1e7bbe74 against the complete official patch SHA256 6df867208253201c56af6a3d2e236cd6a76ee56c36f15d802294d04e3cfdffe3. The change adds a size-bearing stream to Forgejo's package subsystem and supplies stored package blob size to its package file response helper.
- The native router has no package or registry endpoint. Native media upload/proxy routes use a separate remote-stream contract: ReverseProxy validates upstream Content-Length against transferred bytes and handles HEAD and Range independently. This closes only the exact Forgejo package-serving comparison; it does not claim package hosting or close the separate media-proxy qualification.
- Disposition: native_package_registry_absent_no_content_length_port_closed. Relevant source and range-test text were inspected, not executed. No product source, test, changelog, build or live node changed.
- Native API/UI tally moves from 1,294 dispositioned / 118 open-revalidation to 1,295 / 117 / 1,412.
- Receipt: E:\codex-state\native-api-ui-forgejo-package-content-length-no-port-20261022T074736Z\review-receipt.json

## Native API/UI Forgejo project-capability source revalidation - 2026-10-22

- Revalidated exact forgejo/forgejo@7730a8061955bec36221f38d1630d929f248b2c5 against the complete primary diff SHA256 C4485977F504D933FFB4BCAEF9B556999F83A293F50C17D87CA0478DC8EEC230.
- Retained native1921/native1925 evidence records 13 BE project cases, 48 FE focused tests, five read-only Chromium cases, and a social-b then social-a release. These are historical receipts, not a current qualification.
- Current FE source pins for useForgeDiscovery, ForgeDiscoveryPanel, and both focused hook/workflow tests match the saved FE release pins. Current BE forge_discovery.ex hash FE5F2D14166EC2AE45E93DD1B0AFF5C6742B792C9C7F754B7D14887B901207D7 differs from qualified pin 8969734086CE630E8819B813A29D456DF21AA58FD6930EC7EAACDA0A966F11C; forge_fed_object_discovery.ex and its test plus the Forgejo discovery test still match their native1921 pins.
- Keep disposition worlds_project_enabled_features_comparison_pending until the changed BE runtime source is requalified. Tally unchanged at 1,295 dispositioned / 117 open-revalidation / 1,412 total. No current test, build, deployment, or live-node change; 24 shared Node processes remain active.
- Receipt: E:\codex-state\native-api-ui-forgejo-project-capability-revalidation-20261022T075744Z\review-receipt.json

## Native API/UI Pixelfed omitted privacy field revalidation - 2026-10-22

- Revalidated exact pixelfed/pixelfed@063631a4e0a72049dbc0cb9f3958b29bb611d8fe against complete primary diff SHA256 2d22767b04da3010056808dbe30bf84252eb67a2d734f8634f1d1e2297aa4cb2. The upstream fix preserves crawlable when the private-account form omits its disabled field.
- Native FE serializes discovery/indexing fields only when touched or supported; source tests cover omitted-on-unrelated-save, explicit false, and capability-hidden controls. Native BE updates indexable only when the request value is present. These are partial-update semantics for public-post search, not a claim that indexable and Pixelfed crawlable are the same feature.
- Disposition: native_profile_search_indexing_partial_update_already_covered_scoped_closed_release_qualification_pending. This closes only the exact omitted-field comparison. Source tests were inspected, not run; release qualification remains pending. Native API/UI tally moves from 1,295/117 to 1,296/116/1,412. No product source, test, build, changelog, deployment, or live node changed; 24 shared Node processes remain active.
- Receipt: E:\codex-state\native-api-ui-pixelfed-privacy-omission-review-20261022T080214Z\review-receipt.json

## Native API/UI Misskey absent modal child comparison correction - 2026-10-22

- Rechecked exact misskey-dev/misskey@fb16c7f38574ebb9f94226cf800ac2078bf98426 against the retained complete primary diff SHA256 c6251dbcf2c6a39ce416590ed6159796144ab4115354d72db44c220a8c74de32. The patch returns when content.value.children[0] is absent before registering its modal-open mousedown handler.
- Current FE modal-root.tsx has no first-child lookup or matching opened-child listener owner. Its focusModalOnTab null-container guard protects global Tab handling after modal unmount; modal-root-keyboard.test.ts covers that distinct lifecycle case and does not cover an empty modal child.
- Corrected the earlier comparison rationale. The two cases are not equivalent, and the native FE has no matching owner or defect to port. Disposition: native_modal_open_child_mousedown_listener_owner_absent_no_port_closed. This closes only the exact Misskey comparison.
- Current source SHA256: modal-root.tsx c01283f993fab5defef9d6bd380db943ad43f2db56e9dba7e237dea2d2c73adb; modal-root-keyboard.test.ts 87f3c1f52f7e236ebc289ce4325c2464b47f3ae5e8a93259183601ffce7926d7. Official diff SHA256: c6251dbcf2c6a39ce416590ed6159796144ab4115354d72db44c220a8c74de32. Source and test text were inspected; tests were not executed. No product source, test, changelog, build, deployment, or live node changed.
- Native API/UI tally moves from 1,296 dispositioned / 116 open-revalidation to 1,297 / 115 / 1,412.
- Receipt: E:\codex-state\native-api-ui-misskey-modal-empty-child-no-port-20261022T081015Z\review-receipt.json

## Native API/UI Mastodon private-message policy-surface revalidation - 2026-10-22

- Rechecked exact mastodon/mastodon@47d76179227bc2999eefa1cd6221dc073835937b against complete primary diff SHA256 1fc19f81ea464d49165ea7f9361230080bc2ca00bafc18bb0c8bc36ba6b7d259. The patch renames the private-mention policy label in the peer notification controls and changes direct-timeline wording for its redesign.
- Native notification settings are distinct: PUT /notification_settings updates block_from_strangers and hide_notification_contents; accepts_chat_messages controls starting a chat. The notifications filter bar selects an inbox view. No native notification policy control for unsolicited private mentions was found in FE settings/notifications.
- The direct-timeline and compose-form source owners are currently modified in the shared FE tree. Keep disposition private_message_workflow_language_comparison_pending until those current message and confidentiality-warning paths receive scoped qualification. This revalidation does not equate chat admission with unsolicited private-mention policy.
- Current source SHA256: router.ex 9bb9f4e13f40cebacbd4ae22726ea898ad794ac2ac270dd39e1850427e0aca97; util_controller.ex dc73156d93ce789892befa5c7fbca657c45fd94f99c2b25671d22b321258f866; account.ex d2e6182fbfab0649a5f84e971d205dc60fd754958113e8725eb8a7f29c68ea94; user.ex b009cc36c63a842c55d151fe14ffbf2b1d82860d91a81903b5ba20d7b35a9786; messages-settings.tsx f71618b439f3ab932545b8015a93a2bf607db4896ff8d59bf2af358f7a74e5df; filter-bar.tsx 15ab993f7d96c92a2de864a27b0c3111eb1b0d91f930dc8d31fd242360d0495b; direct-timeline/index.tsx 2d13eeab00efa789e792ebaffe56b0c90b266e0817e343cf77e7c6596501320e; compose-form.tsx 8c5f81b9c3331b22980bd1f27a2c462d214a781186b35f093f73db0cdfc048f1.
- Source inspected, tests not run. Native API/UI tally unchanged at 1,297 dispositioned / 115 open-revalidation / 1,412. No source, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-mastodon-message-policy-revalidation-20261022T081827Z\review-receipt.json

## Native API/UI Discourse anonymous site JSON owner comparison - 2026-10-22

- Revalidated exact discourse/discourse@67c4c3c5315ae520157517e105459b0e191b0954 against the complete retained primary diff SHA256 5575fdb46f66315138fd398fa7b2a8b04f9dc7951b4b5831ea17cc0c7ec15384. It invalidates anonymous /site.json after public Discourse sidebar sections are made private, deleted, or reset.
- A current search across canonical BE lib and FE src found no native /site.json route, SidebarSection API, or equivalent public sidebar owner. The previous row also described an ObjectUrlAlias current-row lookup; that separate audience-check follow-up is not part of the Discourse cache owner and remains independently unqualified.
- Disposition: native_sidebar_section_site_json_owner_absent_no_port_closed. This closes only the exact Discourse sidebar/site JSON comparison; no site JSON or sidebar feature is claimed. Source text inspected, no tests run.
- Native API/UI tally moves from 1,297 dispositioned / 115 open-revalidation to 1,298 / 114 / 1,412. No product source, tests, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-discourse-site-json-no-port-20261022T082057Z\review-receipt.json

## Native API/UI Fedify portable tombstone gateway comparison - 2026-10-22

- Revalidated exact fedify-dev/fedify@141f0b07f8fbba0f65bfb3354c24656db7787ee7 against complete retained primary diff SHA256 bb674c9b49b73958ce9593a25a3fa4372c86d725d285fccfcef530f4fc2d96b9. This patch serves FEP-ef61 portable object/actor Tombstones through a gateway fetch endpoint, with requested-ID and DID-key Object Integrity Proof checks.
- Current canonical BE lib and FE src have no portable-gateway route or FEP-ef61 owner. Ordinary ActivityPub Tombstone handling is a separate object route and remains covered by the independent native ordinary-tombstone row.
- Disposition: native_portable_object_gateway_absent_no_port_closed. This closes only the exact portable-gateway comparison; no portable gateway or proof-validation support is claimed. Source and patch text inspected; tests not run.
- Native API/UI tally moves from 1,298 dispositioned / 114 open-revalidation to 1,299 / 113 / 1,412. No product source, test, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-fedify-portable-tombstone-no-port-20261022T082446Z\review-receipt.json

## Native API/UI Fedify empty portable collection comparison - 2026-10-22

- Revalidated exact fedify-dev/fedify@b8d3edffc8f209bf4a4a060e4b02990f8a0b97af against retained primary diff SHA256 e87dba7a5eee504efbf0130672d9de1aa56dbb24e8e4948fb37cbcc8bee0294c. The patch supplies 	otalItems: 0 when a complete, nonpaginated FEP-ef61 portable collection has no explicit counter, so consumers can distinguish an empty collection under FEP-2277.
- Current canonical BE lib and FE src have no FEP-2277/FEP-ef61 portable collection owner or gateway route. Ordinary ActivityPub collection routes are a separate contract.
- Disposition: native_portable_collection_gateway_route_absent_no_port_closed. This closes only the exact portable-gateway comparison; no portable collection support is claimed. Patch and source text inspected; tests not run.
- Native API/UI tally moves from 1,299 dispositioned / 113 open-revalidation to 1,300 / 112 / 1,412. No product source, test, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-fedify-empty-portable-collection-no-port-20261022T083355Z\review-receipt.json

## Native API/UI Fedify portable gateway lookup comparison - 2026-10-22

- Revalidated exact fedify-dev/fedify@e5d2d9ce6423849b0f3d16172bd32ede8cc4e17a against retained primary diff SHA256 c48302aa5572f0f5c9d9a036c0f4cd1725a4e3a85a6d8fd5313113821112e5bb. The patch adds explicit gateway origins to lookupObject() for bare FEP-ef61 portable object IDs and replaces gateway hints.
- Current canonical BE lib and FE src have no FEP-ef61 portable identity or gateway owner; the native router has no portable gateway route. Ordinary HTTP(S) remote-object lookup is separate.
- Disposition: native_portable_gateway_lookup_owner_absent_no_port_closed. This closes only the exact portable-ID lookup comparison; no FEP-ef61 support is claimed. Patch and source text inspected; tests not run.
- Native API/UI tally moves from 1,300 dispositioned / 112 open-revalidation to 1,301 / 111 / 1,412. No product source, test, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-fedify-portable-gateway-lookup-no-port-20261022T083602Z\review-receipt.json

## Native API/UI Fedify compatible-ID relative base comparison - 2026-10-22

- Revalidated exact fedify-dev/fedify@f5a908b7293675ccad1a91b655bf41375b2832ee against retained primary diff SHA256 f9a192b83e7604493607cd28be6cf5f842243c21af5ff5e295c5888ff0fccfb8. It rejects dot-segment compatible portable-ID strings used as relative JSON-LD bases before URL normalization can change identity; ordinary HTTP base behavior remains.
- Current canonical BE lib and FE src have no FEP-ef61 or compatible-ID relative-base parser owner. Other URI parsing and media URL resolution are distinct.
- Disposition: native_compatible_id_base_parser_absent_no_port_closed. This closes only the exact portable-base parser comparison and makes no generic remote-ID canonicalization claim. Patch and source text inspected; tests not run.
- Native API/UI tally moves from 1,301 dispositioned / 111 open-revalidation to 1,302 / 110 / 1,412. No product source, test, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-fedify-compatible-id-base-no-port-20261022T083723Z\review-receipt.json

## Native API/UI Fedify portable gateway origin predicate comparison - 2026-10-22

- Revalidated exact fedify-dev/fedify@84a84179565f814d304cd5c93459c022825af6a9 against retained primary diff SHA256 cf92faa6e52c34e046ddc256bf15deea1d15bbf78e36037a3899299a85ecbab8. The patch centralizes the FEP-ef61 gateway-origin predicate and rejects credentials, non-root paths, and query/fragment components across portable proof, dereference, and vocabulary paths.
- Current canonical BE lib and FE src have no FEP-ef61 gateway property or origin-validation owner, and the native router has no portable gateway endpoint. Ordinary ActivityPub URL validation is a separate contract; origin syntax alone does not authorize network destinations.
- Disposition: native_portable_gateway_origin_owner_absent_no_port_closed. This closes only the exact portable-gateway comparison; no portable actor/gateway support is claimed. Patch and source text inspected; tests not run.
- Native API/UI tally moves from 1,302 dispositioned / 110 open-revalidation to 1,303 / 109 / 1,412. No product source, test, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-fedify-gateway-origin-predicate-no-port-20261022T083957Z\review-receipt.json

## Native API/UI Fedify portable actor gateway contract comparison - 2026-10-22

- Revalidated exact fedify-dev/fedify@d46a94e3f2580b4fe4e0e91970fc160e1d29b5a6 against retained patch SHA256 d496eb814712ddf3a1fac9bf72133e82ccf762c531f6fa01da1709faaf6ee411. The patch requires nonempty HTTP(S) base gateways for FEP-ef61 portable actors and rejects malformed gateway values before proof acceptance.
- Native ObjectID.cast accepts complete HTTP(S) identifiers and returns their original text. Current canonical BE lib and FE src have no FEP-ef61 gateway owner; the router has no portable gateway endpoint. Ordinary ActivityPub actors remain a different contract.
- Disposition: native_portable_actor_gateway_contract_absent_no_port_closed. This closes only the absent portable-actor gateway comparison; no portable actor support is claimed. Patch and source text inspected; tests not run.
- Native API/UI tally moves from 1,303 dispositioned / 109 open-revalidation to 1,304 / 108 / 1,412. No product source, test, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-fedify-portable-actor-gateway-no-port-20261022T084052Z\review-receipt.json
## Native API/UI Fedify portable collections gateway comparison - 2026-10-22

- Revalidated exact fedify-dev/fedify@2c9bf57552a8bda4517aeb77db1142103217647c against retained primary diff SHA256 1e8fb2767c3cd3f7b528c354107d7919bc051aca56933502046005eca28541fd. The patch adds portable collection dispatch through the FEP-ef61 gateway, checks the owning actor and DID against the requested collection, applies the collection authorization callback, preserves portable page IDs with cursor identity and actor attribution, and validates embedded portable actors, activities, and objects with the DID proof policy.
- Current native BE ObjectID.cast accepts only HTTP(S) identifiers; the BE router exposes ordinary outbox, followers, and custom collection routes but no apgateway route. The current BE lib and FE src have no portable gateway, DID identity, or portable proof implementation. Existing HTTP collection authorization and cache behavior are a separate contract; this patch adds no distinct cache-header policy.
- Disposition: native_portable_collection_gateway_and_proof_owner_absent_no_port_closed. This closes only the exact FEP-ef61 portable-collection comparison; ordinary ActivityPub collections remain separate and no portable support is claimed. Source and patch text inspected; tests not run.
- Native API/UI tally moves from 1,304 dispositioned / 108 open-revalidation to 1,305 / 107 / 1,412. No product source, test, changelog, build, deployment, or live node changed.
- Receipt: E:\codex-state\native-api-ui-fedify-portable-collections-no-port-20261022T084632Z\review-receipt.json

## Shared-owner qualification blocker resolved - 2026-10-22

- Dirty/untracked Git status and the total Node process count did not establish active competing writers. Current matching Node processes were Codex UI runtimes; sampled source timestamps predated this operation.
- Captured one bounded, verified source copy per canonical tree: FE 2,183 files / 13,763,377 bytes, BE 3,139 files / 23,174,115 bytes. Existing dependencies are reused; output, cache and reports stay under E:\codex-state\unfathomably-owner-isolation-20261022. Snapshots include the ignored Vite build helper source and Yarn patches. No dependencies or generated builds were copied.
- Current Discourse focus candidate 93a0f72f4b45566ac724f986811e64937686d9a0 passes 35/35 focused cases in two suites from the frozen FE copy, with one test worker. The runner input identity was unchanged. Post-run BE/FE canonical and copied source manifests, HEADs and dependency state all matched their captured identities.
- FE digest: c2734e910277ee0f116e702713b31510984ce98dfb7d36b74349e8d2d637037e. BE digest: 7eaf802408ca1f8fefd0cd8494ebd925770a3d6417a2bfde02c3ddb20dfb1b76. Capture, receipts and post-run drift evidence are in E:\codex-state\unfathomably-owner-isolation-20261022.
- Node 26.10.0 was available for this scoped test; the declared release minimum is 26.12.1. Real-browser layout/full-page, release-runtime and rollout requirements remain open. Native API/UI tally remains 1,305 dispositioned / 107 open-revalidation / 1,412.
- Future qualification uses these frozen copies and verifies canonical hashes before accepting results. Source writeback requires unchanged per-file preimages and reviewed scoped changes; an actual hash mismatch triggers reconciliation. A dirty index alone is not a blocker. This metadata update itself uses preimage hashes and brief exclusive file handles.

## Native API/UI Iceshrimp.NET exact patch review - 2026-10-22

- Recovered both exact commit objects through the public Iceshrimp.NET Git endpoint after the web/API pages served sign-in HTML. The two commits are consecutive on the ledger branch; the source patch files and SHA256 values are retained at E:\codex-state\unfathomably-candidate-dispositions-20261022\iceshrimp-noport.
- `563bbdf3b4e43d2f9c13bd623bcf9bbe737f5d1a` only adds a deprecated users/{id}/bite route alias beside the existing Iceshrimp accounts/{id}/bite route and increments the Iceshrimp Bites extension version. Current Unfathomably BE/FE source has no Bite route, controller, serializer, or Bites capability. Disposition: `native_bite_legacy_route_owner_absent_no_port_closed`.
- `926fcde900703d2f747ed92cfef9e9bbf1ba835b` only makes Misskey `EmojiZipMeta.MetaVersion` nullable. Unfathomably's Pleroma ZIP importer treats archive entries as image files by path and uses its own `pack.json` manifest; it has no Misskey `EmojiZipMeta` deserializer. Existing raw emoji ZIP import remains a separate supported format. Disposition: `native_misskey_emoji_meta_version_contract_absent_no_port_closed`.
- The current BE router, instance view, Pleroma emoji-pack operation, ZIP importer and emoji-pack tests were inspected with source SHA256s recorded in the task-owned receipt. A bounded BE/FE source search found no Bites or Misskey MetaVersion owner. The BE working tree is dirty; no product source, test, build, changelog, dependency or live node was changed by this review.
- Native API/UI tally moves from 1,305 dispositioned / 107 open-revalidation to 1,307 / 105 / 1,412. These exact two rows are closed as no-port comparisons; this does not claim Iceshrimp Bites or Misskey metadata import support.
- Ledger updates use exact row preimages and both metadata files are written only after matching their preimage hashes under exclusive file handles.


## Native API/UI BookWyrm shared-owner resolution - 2026-10-22

- Reviewed BookWyrm commit ac756ce2775aff455c8e3fcf2fe7239dfafae05f against its complete retained patch. It adds the admin Problems view, navigation and route, and a merge-blocking action; the separate data-quality files are in the commit parent lineage.
- Resolved the shared-owner overlap: the native read-only report in Pleroma.BookShelfEntry.DataQuality, BookLibraryQualityController and the FE BookLibraryQuality panel is the single owner for the report behavior. BookWyrm rows 3c92253d7fba and ad10fa48eb86 are related behaviors under this owner, not separate report implementations.
- The native catalogue has no ISBN-driven automatic merge path. The report diagnoses bad identifiers and same-reader duplicate candidates; it does not mutate or merge remote catalogue identities. The peer merge-blocking action therefore has no local mutation endpoint to port.
- Disposition: native_read_only_library_quality_shared_owner_implemented_release_qualification_pending. The earlier 34-case FE report uses component/test hashes that differ from current source. The backend frozen snapshot has broad source drift, so the shared owner still needs current-source qualification.
- Current backend/frontend source hashes, snapshot comparisons, exact upstream patch path and shared-owner mapping are in E:\\codex-state\\unfathomably-candidate-dispositions-20261022\\bookwyrm-quality-shared-owner\\review.json. Patch SHA256=
f23ef6da20531e132dbef6a5b1c362bb7de3d859504aebdf590f6fdfd038cd07
.
- Native API/UI tally remains 1,307 dispositioned / 105 open-revalidation / 1,412 total because release qualification remains pending. No product source, test, changelog, build, dependency or live node changed.


## Native API/UI Dokieli Solid and nanopublication owner review - 2026-10-22

- Reviewed exact linkeddata/dokieli commits c7f7f5ab60ee, d470e23e7049 and 07565d000d2f from their complete primary patches. The changes form one dependency chain: signed nanopublication annotation, Solid/WebID store and outbox registration, nanopub fanout, and an RDF discovery label.
- The local Bookmark composer already publishes a page URL with title, optional note and tags through the native federation workflow. It does not implement Web Annotation oa:Annotation, signed nanopublications, Solid/WebID storage registration, or a nanopub-dependent Announce pair. The generic local annotation wording describes the Bookmark note workflow, not the foreign protocol.
- Closed the three exact foreign protocol comparisons as no-port: publish ordering has no local nanopub/Announce pair; store registration has no Solid/WebID owner; the RDF label has no nanopub registry discovery owner. A separate future Web Annotation protocol feature would require its own product workflow and authorization design.
- Patch hashes, current native source pins and the bounded owner search are retained in E:\\codex-state\\unfathomably-candidate-dispositions-20261022\\dokieli-noport\\review.json and source-search.txt. No product source, tests, changelog, build, dependencies or live node changed.
- Native API/UI tally moves from 1,307 dispositioned / 105 open-revalidation to 1,310 / 102 / 1,412. These three Dokieli changes are closed; this does not claim Solid, WebID or nanopublication support.


## Native API/UI Mastodon announcement dismissal adaptation - 2026-10-22

- Revalidated mastodon/mastodon commit 930b664da58bdf3acb76c88d13462056b04815ed (parent 07144eda6524341446784b1727ca64af3d23ec05) from the retained primary patch and GitHub commit API response. The patch adds a dismiss control, explicit show/hide UI state, and an unread cue; its show/hide constants share one action value and were not copied.
- Adapted the existing FE panel with a close action, per-backend/account dismissal, announcement-revision reopening, an unread cue and visible-item-only acknowledgement. The existing BE POST /api/v1/announcements/:id/dismiss route already enforces authentication and write:accounts; its controller tests cover the scope and per-user read state. No BE product source changed.
- Focused FE qualification passed 50 tests in three files, targeted ESLint, tsc --noEmit, the stable i18n check and diff-check. The full production build and live rollout remain unclaimed.
- Freshly retained GitHub .diff SHA256=
39ec755c156e6bbb52a328bc8b39d1b1493256a2f4b7aae286e953f0d85f4c0e
 and .patch SHA256=
cf5b2b53cea3cd432d1a021a2ef2579eb680edf15d4946775f5615ba8c19f8a2
 both parse with git apply --stat and identify the API-verified commit. The prior ledger evidence SHA256=
f595159e51fe13127bdc04880310c87798c70267689a2efa1d85644834defb49
 differs from these fresh representations and is preserved in the review receipt for reconciliation.
- Disposition remains release-qualification-pending; the Native API/UI tally remains 1,310 dispositioned / 102 open-revalidation / 1,412 total until full qualification and rollout are complete. Review and source pins: 
E:\codex-state\unfathomably-candidate-dispositions-20261022\mastodon-announcement-dismissal\review.json

 ## Native API/UI Mastodon autocomplete lifecycle current-source revalidation - 2026-10-22  - Rechecked Mastodon commit 07144eda6524341446784b1727ca64af3d23ec05 (parent 6d9ddf490d7074ae57371da92ec02150a7f1b929). Its one-file upstream patch adds current onBlur and textareaRef dependencies to three React callbacks. The local adaptation owns the Lexical composer DOM listener/observer lifetime and native range boundaries instead of copying those textarea callbacks. - Current FE source pins confirm the scoped implementation remains in place. The focused autosuggest DOM and mounted Lexical-editor suites pass 29/29; targeted ESLint passes with zero warnings. Full production build and social-a/social-b rollout remain pending. - The fresh primary .diff SHA256= 5891a6e51c4e9090928234494ddf8fda0968913dba4eaebe2a5d0bc01256ce7a  parses with git apply --stat and is stored with its API-verified commit metadata in  E:\codex-state\unfathomably-candidate-dispositions-20261022\mastodon-autosuggest-lifecycle\review.json . The prior ledger hash remains preserved in that receipt. - The row remains release-qualification-pending and the Native API/UI tally remains 1,310 dispositioned / 102 open-revalidation / 1,412 total.
 ## Native API/UI Mastodon FormatJS dependency supersession - 2026-10-22  - Revalidated mastodon/mastodon commit d7bfa8613bb8ab846291a8f2576dc836e50d1bb7 (parent 07cf3942b05912c0e07e54847b351fafb80047ce). It upgrades eslint-plugin-formatjs to 8.0.5, adds two rule exceptions and removes one prefer-full-sentence suppression from a Mastodon alt-text info button. - The current FE already declares, locks and installs FormatJS plugin 8.1.1. Its active localization checks remain explicit; the commit-specific rule exceptions are not active local rules and its alt-text component has no native equivalent. The newer dependency is retained with no downgrade or foreign rule suppression. - Targeted FE ESLint and i18n checks pass. Full strict lint, production build and social-a/social-b rollout remain pending. Row remains release-qualification-pending; tally remains 1,310 dispositioned / 102 open-revalidation / 1,412 total. - Fresh primary patch and API commit metadata are retained in  E:\codex-state\unfathomably-candidate-dispositions-20261022\mastodon-formatjs-upgrade\review.json ; its fresh patch SHA256= 8b9a54ea1f879f7d00b940b361ada7b3be67c3d0f77906b142bdeada4a6ab3b5  and the prior ledger hash is retained in the receipt.

## Native API/UI Mastodon direct-message language disposition - 2026-10-22

- Revalidated mastodon/mastodon commit 47d76179227bc2999eefa1cd6221dc073835937b with parent f109aef701f2fb2222e3cfcf8309ee7aae2f543f. The saved official patch SHA256 is 3b7da09c8e9d5a2c66668e1ee61b473ae2f1d1b69a25c42c0e372fb56273222a.
- Current FE already labels the addressed-post stream Direct messages and says those messages are not end-to-end encrypted and the server can read them. The separate chat setting only controls accepts_chat_messages.
- The FE notification filter bar selects inbox notification types. Current BE notification settings expose block_from_strangers and hide_notification_contents; no filter_private_mentions owner exists in current FE src or BE lib/test.
- Keep the precise Direct messages label because native Chats is a distinct workflow. Do not map the upstream unsolicited-private-mentions label onto chat permission or inbox filtering.
- Disposition: native_direct_message_language_and_confidentiality_already_covered_policy_owner_absent_no_port_closed. This closes this exact terminology and policy-owner comparison only; it does not claim end-to-end encryption or an unsolicited-private-mention policy.
- Focused FE Vitest command: vitest run src/features/account-timeline/account-refresh.workflow.test.tsx --pool=forks --maxWorkers=1; 1 file and 7 tests passed.
- Current FE and BE source pins are recorded in E:\codex-state\unfathomably-candidate-dispositions-20261022\mastodon-messages-language\review.json.
- Native API/UI tally changes from 1,310 dispositioned / 102 open-revalidation to 1,311 / 101 / 1,412 total.
- No product source, changelog, build artifact, dependency or live node changed in this review.

## Native API/UI Pixelfed direct-message shim comparison - 2026-10-22

- Revalidated pixelfed/pixelfed commit 91f54c0d0ff0c3e0538f88c33e770e12eb5e113e with parent 413f606b2017f562523ee006a2f573c2a9c011d1. The retained official .diff matches ledger SHA256 8e0e91013f6768fe13ed4d2bcb489c5c4df5f1956644a3036f450671be3170d1; git apply --stat parses four files and reports 272 insertions and 25 deletions.
- Pixelfed changes its /api/v1/conversations identifier to a participant row id, then adds Mastodon status, context and delete shims for its internal DmMessage model. Its read/delete lookup accepts participant ids and legacy conversation ids.
- Current native ConversationView already returns Conversation.Participation.id. ConversationController read/delete resolve the row with both id and authenticated user id. Existing conversation tests assert the returned direct status and user-specific read state.
- Native status show/delete/context routes operate on Activity records. Show and context enforce Visibility; ActivityPub context queries filter blocked users and restricted recipients. Current tests assert blocked and non-visible direct replies are omitted.
- Native Pleroma Chats use Chat and MessageReference with separate chat-scoped APIs. FE direct conversations use /api/v1/conversations and last_status; chats use separate query owners. No local DmMessage or DmConversation status/context shim owner exists.
- Preserve the native ActivityPub reply graph and separate chat API. Do not add Pixelfed-specific chronological-message ancestors or an ambiguous id fallback. No 32-bit identifier guarantee is claimed.
- Disposition: native_participant_conversation_id_and_activity_scope_already_owned_pixelfed_dm_shims_no_port_closed. This closes this exact Pixelfed compatibility comparison only.
- Current BE/FE source and test pins are recorded in E:\codex-state\unfathomably-candidate-dispositions-20261022\pixelfed-direct-message-shims\review.json.
- No product source, test, changelog, dependency, build artifact or live node changed in this review.
- Native API/UI tally changes from 1,311 dispositioned / 101 open-revalidation to 1,312 / 100 / 1,412 total.

## Native API/UI BookWyrm shared-owner current-source qualification attempt - 2026-10-22

- The shared owner remains the single native Book Library Quality report. Its BE runtime, controller, API operation, router/view owners and focused test pins still match the saved review; the FE component/data/test pins match. The current FE locale file has since changed to add book correction and quality labels; its current-source focused tests and locale consistency check passed.
- FE focused Vitest passed 27/27 across two files under Node 24.16.0; the repository declares Node range >=26.12.1. Targeted ESLint passed with zero warnings. The locale snapshot check passed and confirmed the generated locale files were unchanged during that check.
- BE test invocation reached dependency compilation but did not execute ExUnit. After fetching only locked test dependencies with --check-locked, compilation stopped in majic because src/libmagic_port.c requires arpa/inet.h, which is unavailable in the Windows/MSYS2 toolchain. WSL is not installed. mix.lock remained byte-identical; no BE source or test files were edited by this attempt.
- The exact current source pins, commands and results are retained in qualification-attempt-20261022T180849Z.json. The BookWyrm shared-owner row and its related rows remain qualification-pending; this attempt does not change the Native API/UI tally of 1,312 dispositioned / 100 open-revalidation / 1,412 total.

## Native API/UI Fedify portable gateway key-owner proof reuse no-port - 2026-10-22

- Revalidated exact fedify-dev/fedify commit db2b8571b5bf16d558665a935ab653b8aadebd55 against the complete official diff SHA256 0c848525b6eb62223575464fe813de78b1f320a7bcf423e75e10f252e93f8da1. The 12-file patch adds exact-key-instance proof reuse for FEP-ef61 portable gateway keys, binds the verified actor document to key ID, owner and material, promotes evidence only after signature verification, and expires it no later than the cache or proof.
- Current native ObjectID casting accepts only HTTP(S) identifiers; Signature maps HTTP(S) key IDs or acct identities resolved to HTTP(S) actors. Current collection identity tests reject ap: and ap+ef61: IDs and assert unsupported /.well-known/apgateway discovery returns 404. Shared HTTP key-document resolution is a separate bounded same-origin actor-delegation workflow. FE source has no FEP-ef61 portable ID or gateway owner.
- Disposition: native_fep_ef61_portable_gateway_key_proof_reuse_owner_absent_no_port_closed. This closes only the exact portable gateway key-owner proof-reuse comparison; no portable actor or gateway support is claimed.
- Source pins and scoped searches are recorded in E:\codex-state\native-api-ui-fedify-portable-proof-revalidation-20261022\review.json. Existing regression sources were inspected; tests were not run because no local owner change was justified.
- No product source, test, changelog or live node changed in this disposition.
- Native API/UI tally changes from 1,312 dispositioned / 100 open-revalidation to 1,313 / 99 / 1,412 total.

## Native API/UI Fedify bounded alternate document resolution - 2026-10-22

- Revalidated fedify-dev/fedify@2659f5ae566621106b7f3a450f99197a236b63a1. The official 7-file patch hash is 691c73aff95fb8e9e2a78246b15f6e2c744131f2d53ba310b6b26824a9f0448f. GHSA-97w4-f4rq-mgqm identifies alternate links resetting the redirect cap and visited set and dropping caller cancellation during remote key and document resolution.
- Native signed key resolution calls Pleroma.HTTP.SharedKeyDocument. It reads same-origin JSON key and actor documents under one owned deadline, request and byte budget; it does not parse Link or HTML alternates. Native ActivityPub object fetch calls Object.Fetcher, ActivityPubDocument and RemoteDocument, which share a 20-transition visited set across HTTP redirects and Link/HTML alternates, plus a total deadline, request and aggregate-byte limits.
- There is no inbound generic JSON-LD document loader in the current BE manifest or call sites. JSONLDContext emits locally embedded outbound terms; DataIntegrityProof does not dereference arbitrary proof URLs or JSON-LD contexts. Current source and test pins are in E:\\codex-state\\native-api-ui-fedify-alternate-resolution-disposition-20261022\\review.json.
- Disposition: native_alternate_document_budget_and_key_resolution_already_owned_no_port_closed. This closes only the alternate-document resolution comparison against the current native key and ActivityPub document owners.
- The targeted BE regression test sources were inspected and pinned; tests were not run because no local change was justified. No product source, changelog, build or live node changed in this disposition.
- Native API/UI tally changes from 1,313 dispositioned / 99 open-revalidation to 1,314 / 98 / 1,412 total.

## Native API/UI Fedify portable assertionMethod key reference - 2026-10-22

- Revalidated fedify-dev/fedify@e3c5ef8e373fa6f7edbb3de13b8158ba906a89f2 against the official 3-file patch, SHA256 c5c33b5ffbbd19c25f912ba1f1561c0c11030b93cd02c870a688d0a455791641. The patch permits a portable actor publicKey URL reference when assertionMethod embeds that key, and adds a signed gateway-request regression test.
- Native Pleroma ObjectID accepts HTTP(S) identifiers only. Existing BE tests reject ap: and ap+ef61: identifiers and verify that /.well-known/apgateway returns 404. The shared signing-key fetcher supports same-origin HTTPS key references for HTTP signature delegation; its documented boundary excludes portable gateway authorization. No FE portable actor or gateway implementation was found.
- Disposition: 
native_portable_gateway_assertion_key_reference_owner_absent_no_port_closed
. The exact portable actor/gateway key-proof owner is absent, so this comparison has no native owner to extend. Source and regression pins are retained in 
E:\codex-state\native-api-ui-fedify-assertion-method-reference-20261022\review.json
.
- Current source and test files were inspected; tests were not run because no native portable gateway owner exists to change. No product source, changelog, build or live node changed in this disposition.
- Native API/UI tally changes from 1,314 dispositioned / 98 open-revalidation to 1,315 / 97 / 1,412 total.

## Native API/UI Fedify compound portable proof signature boundary - 2026-10-22

- Revalidated fedify-dev/fedify@87ce346545628c22b235781a4774f7a03e784377 against the official 5-file patch, SHA256 d4e7d785f3b22c5e2fc8a65d84e2623b3041397303a766995cb1c1bd2debfd8d. The handler excludes only the activity-level Linked Data Signature before recursive compound portable-proof checks; the added tests retain embedded signature fields in nested proof inputs.
- Native DataIntegrityProof accepts one proof map, and its JCS input drops the top-level proof and signature fields. The forwarded-activity verifier uses that single-proof path. The separate FEP-c390 IdentityProof verifier removes only the proof field; its real-signature regression proves that deleting an extra signed signature property invalidates the proof. No recursive compound portable-object verifier exists in the BE.
- Disposition: 
native_compound_portable_proof_owner_absent_signature_boundary_covered_no_port_closed
. The compound portable-proof owner is absent and the analogous native one-level boundaries already implement the intended signature treatment. This does not claim portable compound-proof support. Source and test pins are retained in 
E:\codex-state\native-api-ui-fedify-compound-proof-detach-20261022T183905Z\review.json
.
- Current source and regression tests were inspected; tests were not run because no local code change was justified. No product source, changelog, build or live node changed in this disposition.
- Native API/UI tally changes from 1,315 dispositioned / 97 open-revalidation to 1,316 / 96 / 1,412 total.

## Native API/UI Fedify portable inbox forwarding budgets - 2026-10-22

- Revalidated fedify-dev/fedify@24fc6f367c5bd258aa500526f499be24bf85b780 against the official 8-file patch, SHA256 af7c9591a0ca3abd3bfaecaf07e2ce1f601186f434f3638ab8fc97b3235a52d8. It configures only portable inbox forwarding: maximum gateway targets, a per-activity/gateway CAS claim TTL, and a deadline for immediate sends without an outbox queue. The upstream test for maxTargets zero confirms the received activity is still processed while forwarding is disabled.
- Native Pleroma accepts HTTP(S) identifiers only and returns 404 for /.well-known/apgateway. ActivityPub.get_recipients builds the actual addressed recipient list; Federator.Publisher enqueues ordinary publication jobs with database uniqueness and queue-configured retries, and PublisherWorker applies bounded delivery timeouts. That pipeline has no portable gateway targets or 30-day KV CAS claim.
- Disposition: 
native_portable_inbox_forwarding_owner_absent_no_port_closed
. The native portable inbox forwarding owner is absent. Applying maxTargets or a long-lived gateway claim to ordinary recipient delivery would suppress intended recipients or conceal a failed queued job; no native source change is justified. Source and test pins are retained in 
E:\codex-state\native-api-ui-fedify-forwarding-budget-20261022T184142Z\review.json
.
- Current source and queue regression tests were inspected; tests were not run because no portable inbox forwarding owner exists to change. No product source, changelog, build or live node changed in this disposition.
- Native API/UI tally changes from 1,316 dispositioned / 96 open-revalidation to 1,317 / 95 / 1,412 total.

## Native API/UI Fedify portable WebFinger null subject - 2026-10-22

- Revalidated fedify-dev/fedify@6289fa2bf53a874cd71c64ca4ed57015ed0acc5e against the official 2-file patch, SHA256 dec9223c553fd2f81b482c220f3d2480c1588fbb4b2491c7818c067ab3620803. For a hostless acct alias with no username, the patch keeps the original resource string as the WebFinger subject instead of constructing acct:null@host.
- Native WebFinger resolves acct resources only when they match a username and configured host, or resolves an already-known HTTP actor ID. Its subject builder emits an acct subject only when the mapped nickname is non-empty. Current WebFinger tests cover regular local, remote, custom-handle and Unicode-name subjects; they do not implement portable actor aliases. Native ObjectID accepts HTTP(S) only, and the portable gateway route remains an honest 404.
- Disposition: 
native_portable_webfinger_hostless_alias_owner_absent_nonempty_subject_guard_no_port_closed
. No native hostless portable-alias mapping owner exists, and the adjacent empty-nickname subject case is already guarded. This does not claim FEP-ef61 WebFinger support. Source and test pins are retained in 
E:\codex-state\native-api-ui-fedify-webfinger-null-subject-20261022T184607Z\review.json
.
- Current source and regression tests were inspected; tests were not run because no native portable-alias owner exists to change. No product source, changelog, build or live node changed in this disposition.
- Native API/UI tally changes from 1,317 dispositioned / 95 open-revalidation to 1,318 / 94 / 1,412 total.

## Native API/UI Fedify portable WebFinger identity discovery - 2026-10-22

- Revalidated fedify-dev/fedify@647882f56cf5684903fd2c8c98d36b7dc00275c9 against the official 15-file patch, SHA256 457cdad702731a490d6cc90972185ded8b30471626208e3e1883252510c710a9. It adds portable actor WebFinger subjects and aliases, compatible-ID discovery, and proof-gated portable object and handle lookup through gateways with a five-request cap and cancellation support.
- Native WebFinger resolves standard username@configured-host resources or known HTTP actor IDs; it has no portable alias mapper. ObjectID accepts HTTP(S) only, and current BE tests reject ap/ap+ef61 identifiers and return 404 for /.well-known/apgateway. The upstream lookup, actor, and WebFinger paths therefore have no native protocol owner.
- Disposition: 
native_portable_webfinger_discovery_owner_absent_no_port_closed
. This is a full FEP-ef61 portable discovery capability, not a local WebFinger correction. No native code change is justified, and no portable actor support is claimed. Source and test pins are retained in 
E:\codex-state\native-api-ui-fedify-webfinger-portable-identity-20261022T184754Z\review.json
.
- Current source and relevant regression tests were inspected; tests were not run because no native portable discovery owner exists to change. No product source, changelog, build or live node changed in this disposition.
- Native API/UI tally changes from 1,318 dispositioned / 94 open-revalidation to 1,319 / 93 / 1,412 total.

## Native API/UI Fedify delivery-not-awaited router qualification - 2026-10-22

- Revalidated fedify-dev/fedify@8ddde7bd6f7b7e98043618c597c9f344faaf936b against the previously captured complete primary diff. The native inbox controller returns retryable HTTP 503 with Retry-After 60 when durable Oban insertion fails, and follower synchronization waits for accepted handoff.
- The isolated social-b QA used the canonical BE source archive SHA256 9d399f9177b3a6d119dbb6a8467b5fcf8371f7fe9163f725b506cf589aabce09, controller SHA256 188c8ba61692537875149587d80c9839b6464f7ee9eb40dc0adaec09a49b95d2, and router test SHA256 ff35430f6796638fb8cf0484df60a5952550631733a4b4c99ff6d6e6e3ff0fc9.
- Focused Mix qualification passed 13 tests with exit 0, including the 12 handoff controller/Federator tests and the real-router case. Router assertions cover status 503, Retry-After 60, durable queue handoff arguments, and suppressed follower synchronization.
- The private QA PostgreSQL stop receipt says server stopped; follow-up pg_ctl status and the 55432 listener probe confirmed no private database remained. Qualification stayed in the isolated network namespace and did not change /opt/pleroma or the live service.
- Disposition: native_durable_inbox_handoff_route_qualified_release_pending. The router gate is closed. Canonical FE/BE release synchronization, changelog updates, social-a/social-b deployment, and live verification remain required.
- Native API/UI tally changes from 1,319 dispositioned / 93 open-revalidation to 1,320 / 92 / 1,412 total.

## 2026-10-22 source revalidation: durable ActivityPub inbox handoff

- Confirmed the canonical BE still contains the previously qualified retryable durable inbox handoff implementation and router regression. Current `activity_pub_controller.ex` and `inbox_handoff_router_test.exs` SHA-256 values match the recorded qualification receipt (`188c8ba61692...` and `ff35430f6796...`). The direct inbox handoff regression is also present.
- Added the missing release-qualification changelog entry in `changelog.txt`.
- The previously recorded focused qualification remains the evidence; tests were not rerun in this audit slice. No FE source or live node changed. This candidate remains release-pending and is not counted as another matrix-row closure; Native API/UI tally remains 1,320 dispositioned / 92 open-revalidation / 1,412 total.


## Native API/UI Discourse queued reply parent context current-source qualification - 2026-10-22

- Requalified the previously reviewed discourse/discourse@49ef283b6d0ffb1c65dabcf70481b65d05b74e5d against the current canonical BE source. ActivityDraft resolves the stored reply parent and applies its visibility, type, reply and group constraints instead of trusting client-supplied cached fields.
- The isolated social-b QA source and all eight test files in the 078 qualification scope matched their current canonical BE hashes. Mix ran with warnings-as-errors and seed 700078; the focused result was 83 passed with exit 0, including the expanded 13 parent-context regressions.
- Mix also emitted a follow-on 0-test summary after the 83-pass result. The qualification gate required the successful test command exit and at least 80 passing tests. PostgreSQL stopped cleanly; pg_ctl reported no server running and port 55432 had no listener after the run.
- Disposition: native_persisted_reply_parent_context_qualified_release_pending. This closes the stale-current-source qualification gap; canonical FE/BE release synchronization, requested changelog verification, social-a/social-b deployment and live checks remain required.
- Native API/UI tally changes from 1,320 dispositioned / 92 open-revalidation to 1,321 / 91 / 1,412 total.

## Native API/UI Mastodon contextual mobile composer and sidebar focus qualification - 2026-10-22

- Revalidated mastodon/mastodon@87de690f9b250a40f66930cbe4e295b02b530a01 against the complete official four-file patch, parent 6511e595ecf36205a1745965de4563aaea67f9b6. The full .diff is 9,284 bytes with SHA256 D430D9488BE7B4E40B35B6890295BF48D062E87E2C2E45CD153F5FA4C05EC840; it is saved at E:/codex-state/unfathomably-candidate-dispositions-20261022/mastodon-mobile-contextual-composer-87de690/87de690f9b250a40f66930cbe4e295b02b530a01.diff. The older stored patch hash did not match this complete endpoint artifact, so the byte-pinned full diff supersedes the earlier context-omitted evidence.
- The native FE already hides its mobile post action on unrelated and specialized routes through its explicit route allowlist, while preserving actual post and group composer contexts. Focused route/component Vitest passed 60/60 across mobile-compose-context.test.ts and floating-action-button.test.tsx.
- The upstream inert offscreen-navigation change maps to the native sidebar modal boundary. sidebar-dialog.test.tsx passed 9/9, including closed controls absent from the document, modal focus containment/restoration and Escape dismissal.
- The native mobile action opens the compose modal and has no minimized-composer branch, so the upstream minimized floating-button redesign has no direct local counterpart. Three click cases emitted non-failing React act warnings from InlineSVG; all 69 tests passed with exit 0. Runtime was Node v24.16.0 and Vitest 5.0.3.
- Disposition: native_mobile_contextual_composer_route_and_focus_boundary_qualified_release_pending. No FE source changed in this revalidation. The requested FE changelog and canonical HA release remain pending.
- Native API/UI tally changes from 1,321 dispositioned / 91 open-revalidation to 1,322 / 90 / 1,412 total.

## Native API/UI Mastodon iOS modal scroll current-source revalidation - 2026-10-22

- Revalidated mastodon/mastodon@3640cbe10c3de6f0e8313280bfc62b50f6b3cdba against the complete official two-file patch, 2,240 bytes, SHA256 86943AB4E9A7D1406CF956E5C38F10C7BEB7C160AE9C8DEE827711DBEBD70903 (saved at E:/codex-state/unfathomably-candidate-dispositions-20261022/mastodon-ios-modal-3640cbe/3640cbe10c3de6f0e8313280bfc62b50f6b3cdba.diff). The earlier recorded patch hash did not match this complete endpoint artifact.
- Current ModalRoot retains a hit-testable padded scroll surface and dismisses only when the padded wrapper itself is the target. The focused current-source run passed 22 of 23 tests; the remaining discard-confirmation test uses a fixture with editorState, while the current confirmation helper and compose reducer use text/initialText. This is a stale fixture, not proof of a source regression.
- The old 42/42 receipt is pinned to a different ModalRoot SHA and does not qualify the current source. Real iOS/WebKit scrolling and dismissal remain unverified; no browser/device run was available in this slice.
- Row disposition remains native_ios_modal_hit_testing_implemented_qualification_open. No source changed and the Native API/UI tally remains 1,322 dispositioned / 90 open-revalidation / 1,412 total.

## Native API/UI BookWyrm shared-owner current-source qualification - 2026-10-22

- The BookWyrm refs 3c92253d7fba, ac756ce2775a and ad10fa48eb86 map to one native Book Library Quality report owner: Pleroma.BookShelfEntry.DataQuality, BookLibraryQualityController and the FE BookLibraryQuality panel. This is one implementation for three related candidate records. No separate report or merge mutation endpoint was added.
- Current-source BE qualification matched 20 of 20 source pins, passed the scoped formatter check and mix compile with warnings as errors, and passed 173 tests across nine files. The runner exited 0. Private PostgreSQL stopped cleanly and port 55432 has no listener.
- Current-source FE qualification matched 13 of 13 source pins on Node 26.12.1. Focused Vitest passed 50 tests across three files. Targeted strict ESLint passed six files with zero warnings. The locale snapshot check passed.
- Receipts: native-api-ui-bookwyrm-oauth-qualification-20261022.json SHA256 C2ECF8E5B453982A793071698429E5B315A0B4A622E980999F4262802C103C47; BE QA archive SHA256 885E668374EC91B6B3362E373315F1D80B8AA6D92A3E44DC98BC9F57C865A5A3; FE receipt SHA256 4ADC05FC485CC4E65BAFE4515DF1DEC1253FF7E90A0E94E3DE1BCAEDDF6F755F.
- This supersedes the 2026-10-22 host qualification attempt at 18:08Z, which did not execute ExUnit because arpa/inet.h was unavailable. It does not qualify automatic catalogue correction, duplicate merging or the release.
- Updated the 3c92253d7fba row from native_book_quality_workflow_implemented_qualification_open to native_book_quality_workflow_implemented_release_qualification_pending. The other two rows retain their release-qualification-pending dispositions. Native API/UI tally changes from 1,322 dispositioned / 90 open-revalidation to 1,323 / 89 / 1,412.
- Release qualification, canonical BE/FE changelog synchronization and both social-a/social-b deployments remain pending. No product source, changelog, build artifact, dependency or live node changed in this batch.

## Native API/UI Lemmy OAuth diagnostics current-source qualification - 2026-10-22

- Reconciled Lemmy webber-io/social-app@87233c6fc5b58ca41453b9e4b1fee69f865c1a3f against the current isolated qualification receipt. The native AT Protocol OAuth diagnostics owner has one implementation; this is separate from the three-row BookWyrm shared owner.
- The BE qualification receipt matched 20 of 20 current source pins, passed scoped formatting and mix compile with warnings as errors, and passed 173 tests across nine scoped files. The runner exited 0. Ten OAuth failure-stage log lines were expected from failure-path tests. Private PostgreSQL stopped cleanly and port 55432 has no listener.
- Receipt: native-api-ui-bookwyrm-oauth-qualification-20261022.json SHA256 C2ECF8E5B453982A793071698429E5B315A0B4A622E980999F4262802C103C47; BE QA archive SHA256 885E668374EC91B6B3362E373315F1D80B8AA6D92A3E44DC98BC9F57C865A5A3.
- Updated the Lemmy row from native_oauth_response_diagnostics_implemented_qualification_open to native_oauth_response_diagnostics_implemented_release_qualification_pending. Native API/UI tally changes from 1,323 dispositioned / 89 open-revalidation to 1,324 / 88 / 1,412.
- Canonical release qualification, changelog synchronization and social-a/social-b deployment remain pending. No source, changelog, build artifact, dependency or live node changed in this batch.

## Native API/UI Discourse upload lifecycle current-source requalification - 2026-10-22

- Revalidated discourse/discourse@d388a1cdda6ece0830137071e74437dead520f7d against current canonical FE source. Ten recorded source owners matched, including nine FE source/test files and the upload lifecycle comparison document.
- The focused upload/action/reducer/video qualification passed 92 tests across five files and 15 Vitest suites on Node 26.12.1. Strict ESLint passed the nine FE source/test files with zero warnings. The current qualification receipt SHA256 is A6B6CA57DBEE536BCA4C9C8432E74C3E6C99B4C76CC57662D6E4235BCA6FEC54.
- A broader seven-file run also included clipboard and event editor workflows. Seven assertions in those two adjacent suites failed because their editor fixtures lacked the React Redux Provider. They are outside this upload lifecycle row and remain separate. This note does not claim a full FE suite pass.
- Updated the row from native_upload_lifecycle_repairs_implemented_qualification_open to native_upload_lifecycle_repairs_implemented_release_qualification_pending. Native API/UI tally changes from 1,324 dispositioned / 88 open-revalidation to 1,325 / 87 / 1,412.
- Consolidated release qualification, changelog synchronization and social-a/social-b deployment remain pending. No product source, changelog, build artifact, dependency or live node changed in this requalification.


## Native API/UI Funkwhale compound copy-control current-source qualification - 2026-10-22

- Revalidated funkwhale/funkwhale@64dde65ad75603c16e7712b23c0906fe78c5864b. The current canonical FE source and test pins for the native copyable field match the retained native-084 manifest: copyable-input.tsx 3ade387c0575e6369ffac20409ea9dbc0ea3e4103caba2e35900c35df2de1d2d; copyable-input.geometry.test.tsx d7def550da26e5cdaa2e51cac461f82a8a50009d33aa87470ceff5ee5f1aaf8c; ui/input.tsx 96e269473078a543fb86e84698ab8e3f4b48bd30d8b7c01c7b7b6f2ce0e25b5b; ui/useButtonStyles.ts 80970dcd225ccdf5cb2fcc7acc3885772e3589e134291be3607e328e4c188a55.
- Receipts: native-084-qualification.json SHA256 1A5EB4F65AAEA20B9159F519C1CEE97CE898E4B6CEB8C8A4A3E0EF47AA66531E; native-084-input-manifest.json SHA256 A416C74175E3ECC8B10158B5FC8A21D8057018162A780C61D1291B84F50D529F; native-084c-browser-result.json SHA256 6AE677CFE1D7C0E42F55D47183E33CF324F86F9F01BD95D7CC4F75E92C4BA1FD. The scoped receipt records 28 unique current-source cases, strict scoped ESLint exit 0, and 8 read-only browser scenarios with 80 control and 8 adornment measurements and zero browser signals.
- The original test evidence retains six failures on original-owner controls and an earlier worker-start timeout; it is not described as a clean full test command. Current tailwind.css and tailwind.config.ts diffs relocate keyframe bodies without changing the copyable control geometry classes. Consolidated CSS/build qualification and the recorded PostCSS from-option warning remain open.
- Updated the ledger row from native_compound_control_geometry_qualification_open to native_compound_control_geometry_scoped_qualified_release_pending. Native API/UI tally changes from 1,325 dispositioned / 87 open-revalidation to 1,326 / 86 / 1,412. This is scoped qualification only; FE release qualification, changelog synchronization, immutable artifacts and social-a/social-b deployment remain pending. No source or changelog changed, and no test was rerun because the candidate owner pins match the receipt.


## Native API/UI Mastodon iOS modal current focused test revalidation - 2026-10-22

- Re-ran the current modal-root-background.workflow.test.tsx against the canonical FE tree. The 10 tests passed on Vitest 5.0.3 / Node 24.16.0; pinned Node 26.12.1 was not used. The current test file SHA256 is 3EB458FF70C91CA2F7D618F0E720A4EB7F51B921B9C67E71D4FC9F9D7A630A06 and ModalRoot source SHA256 is 02DE26F2149BC50053F1D68BA1DA0A791510E4E19C276DAB852CE11ED7F1210A.
- Receipt and raw output are under E:/codex-state/unfathomably-mastodon-ios-modal-20261022T222859Z: qualification-receipt.json SHA256 1025E37E19742F0ED80E662CFACF46CE17D3D19209E1A61C6412DC1CB56D7345; vitest.log SHA256 D97C4E32AE32479E9456159E4A1B36441E8E4BFBE652B3C1B7D5AD0EC6B54298.
- This focused test covers the modal hit-test/discard interaction, not actual iOS/WebKit scroll gestures or dismissal. The row remains native_ios_modal_hit_testing_implemented_qualification_open and Native API/UI tally remains 1,326 dispositioned / 86 open-revalidation / 1,412 total. No product source, changelog or deployment changed.


## Native API/UI Pixelfed bounded delete keyset current-source qualification - 2026-10-22

- Revalidated pixelfed/pixelfed@fbd5726d40a3ce3a906438b1b5de8b96162b8984 against the current canonical BE source. The current repository chunker and two scoped test files match the retained qualification pins: lib/pleroma/repo.ex d156e8a36dd1aac6b48a69872f480eec963b9d60edcd52535af30d33f2874859; test/pleroma/repo_chunk_stream_test.exs e5cbaaae3626c41fc5121d6a187cc59326b55f7b41fe757f63bbe97eb848cb54; test/pleroma/repo_test.exs 4457582a0c128e83029a688acff49138ab07c15c68d107a80c817764478bc62f.
- The pinned Elixir 1.20.1 / OTP 29.1.1 receipt passed all 16 selected ExUnit cases, warnings-as-errors compilation and formatting. The linked three-owner strict gate passed with exit 0. Receipts: native915-keyset-qualified.json SHA256 6BF7B080DBABB1C2A2920B6ECF4219D6CFF85681C6C36725B77988874BE2E719; native916-keyset-strict.json SHA256 704759417D8AD2C487531B60AFBA29F1B9D1BC21280F6D5A3B11DD961666E9B0.
- Updated the row from native_keyset_order_and_boundary_release_qualification_open to native_keyset_order_and_boundary_scoped_qualified_release_pending. Native API/UI tally changes from 1,326 dispositioned / 86 open-revalidation to 1,327 / 85 / 1,412. This is candidate-scoped qualification only; BE release qualification, changelog synchronization and social-a/social-b deployment remain pending. No source or changelog changed in this revalidation.
## Native API/UI Mastodon/Ghost shared Vite HTML owner current-source qualification - 2026-10-22

- Requalified mastodon/mastodon@2d25dda4322c4139b9c779ee1846f9205f98a57f and TryGhost/ActivityPub@277a8b279248b796dca890bad95bfb82f69373bd as two candidates sharing one current FE build owner. The complete upstream patch hashes are pinned in the qualification receipt.
- The obsolete vite-plugin-html owner was replaced by the explicit Vite indexHtmlPlugin. The current dependency graph contains no dotenv, node-html-parser, or vite-plugin-html. No FE source changed in this qualification.
- Receipt: E:\codex-state\native-api-ui-shared-html-owner-20261022\qualification-receipt.json SHA256 9502A56A9615D61C1D65C8AA58FB002C03C00D4265E46D77C945C453EC0377F7. On Node v26.12.1, the focused plugin tests passed 16/16, strict ESLint exited 0, and the isolated production build exited 0 with 1,982 files. Built index.html SHA256: 18E56C586D177C42CB9073E92FEB36E572E3126E1B6E17987CB8DE4012E6E3AA.
- Both rows move from native_html_owner_replaced_qualification_open to native_html_owner_replaced_qualified_release_pending. This is one owner qualification recorded against two exact candidates; canonical release qualification, changelogs and social-a/social-b deployment remain pending.
- Native API/UI tally changes from 1,327 dispositioned / 85 open-revalidation to 1,329 / 83 / 1,412 total.

## Current-source and upstream mapping revalidation - 2026-10-22

- Supersedes the earlier statement that Mastodon commit `ed6f3be007001e3e9b96e63cd0e8c4cef23752cd` still lacked RFC 9421 ML-DSA-44 key resolution. Current BE source resolves an ML-DSA-44 Multikey only when the exact actor-controlled key is delegated through `assertionMethod`; the HTTP verifier requires the exact `ml-dsa-44` label and exact public-key/signature sizes. The focused test file covers valid verification, non-delegated keys, label mismatch, and malformed sizes, guarded by runtime crypto capability. The BE changelog already records this implementation. No additional source change is needed.
- Qualification remains pending. The Windows test build previously stopped in `majic` because `arpa/inet.h` is unavailable; WSL is not installed, and the pinned Midcom Linux host has no Elixir or Mix. No packages or toolchains were installed and no test was claimed as passing.
- The live `fedigroups.social` NodeInfo endpoint reports Mastodon 4.5.7. Its help describes service-specific public-post boosting and group controls. The separate `guysoft/fedigroup` GitHub project is a pre-alpha codebase, not the implementation behind this service; do not use it as the FediGroups source mapping.
- The microblog.pub mirror identifies SourceHut as its development host. Direct SourceHut access returned HTTP 418 in this audit environment; its GitHub mirror last reported a push in 2023, so that mirror cannot prove the current upstream head. Keep this head mapping unresolved rather than treating stale mirror history as current.
- No product source, release changelog, build artifact, or live node changed during this revalidation.
## Native API/UI Mastodon iOS modal scroll disposition - 2026-10-23

- Revalidated exact row mastodon/mastodon@3640cbe10c3de6f0e8313280bfc62b50f6b3cdba against the current canonical FE source. The pinned Node v26.12.1 runtime and Vitest 5.0.3 passed all 10 tests in src/components/modal-root-background.workflow.test.tsx. Current test and modal module hashes are recorded in the ledger row and receipt.
- The passing workflow covers modal hit-testing and discard behavior. It does not exercise actual iOS/WebKit overflow scrolling or dismissal. Disposition: native_ios_modal_scoped_qualified_release_pending_ios_webkit_scroll_deferred. Defer only target-runtime qualification until real iOS/WebKit access is available; no device-level pass is claimed and no product source changed.
- Native API/UI tally changes from 1,329 dispositioned / 83 open-revalidation to 1,330 / 82 / 1,412 total. Release build, changelog synchronization and social-a/social-b deployment remain pending.
- Receipt: E:\codex-state\native-api-ui-mastodon-ios-modal-node26-20261023T000756Z\qualification-receipt.json SHA256 935F6956F6AD9AD9CF516B4818EF1B46F329B172676C7EAF46273B4332C566C0; log SHA256 9F9F01ED7690859D48ECD530B04EEB23705536DA571FCD259997D5CC46C14272.
## Native API/UI shared dependency candidate revalidation - 2026-10-23

- Revalidated 32 exact repository/full-SHA dependency candidates against their primary GitHub patches and the current canonical FE dependency owner. Thirty-one patch headers matched their ledger SHAs; the remaining Manyfold merge commit was verified through the GitHub API SHA and its exact yarn.lock file patch. All reviewed changes were package manifest or lockfile changes only.
- Sixteen exact packages have no canonical FE direct or transitive dependency owner and are closed as unused dependency lock updates. The other sixteen are already locked at the upstream target or a newer version and are closed as source-compared coverage. No product source or dependency lock was changed.
- Evidence pins the exact upstream patch bytes, the 32-row patch manifest, and current canonical FE package.json/yarn.lock hashes in each ledger row. Full FE release qualification, changelog synchronization and social-a/social-b deployment remain pending for the implementation batch.
- Native API/UI tally changes from 1,330 dispositioned / 82 open-revalidation to 1,362 / 50 / 1,412 total. Patch manifest: E:\codex-state\unfathomably-native-dependency-review-20261023\dependency-patch-manifest.json SHA256 5A2707D1A3516B2458EBBB7ACAFC5BAF32A95F7A20BD63F03D908A1D6801442F.
## Native API/UI dependency candidate revalidation - 2026-10-23

- Revalidated six exact upstream dependency candidates against the canonical FE manifest and Yarn lock. Five are already at the target or a newer compatible version. The Sentry Node update has no FE Node runtime owner; the shared Sentry core and browser, React and types packages are already at 10.75.3.
- Closed all six as already covered by exact source comparison. No FE dependency or product source changed in this disposition batch. FE full release qualification, changelog synchronization and social-a/social-b deployment remain pending.
- Evidence includes the upstream patch SHA256 and canonical FE package.json (7149cc4b04c6d151ec05154c16cb7b81a1cafaed47b5fab48f7f6ac067584474) and yarn.lock (ff6892c0af70f5dc013a2557fa88a796e66d48bbfed4f7db61330bd92b7f546a) hashes in each row.
- Native API/UI tally changes from 1,362 dispositioned / 50 open-revalidation to 1,368 / 44 / 1,412 total.


## Sharkey input and select focused current-source qualification - 2026-10-23

- Re-ran the current input and select geometry tests for TransFem-org/Sharkey@2f1b726a80e0db8b5aa6273afb69c578882c1481 on Node v26.12.1 and Vitest 5.0.3. Two files passed with 24 tests; the one-worker run took 65.26 seconds.
- Current source/test hashes remained unchanged: input.tsx 96E269473078A543FB86E84698AB8E3F4B48BD30D8B7C01C7B7B6F2CE0E25B5B; select.tsx BAE952BB72D3F9F64C819B3E230955BB666F12A061D9645A4B56B3189CFC1DF3; input.test.tsx 40A6D3E607EEF5D469F940716BF4579B81615915E13254D5787FE5140C0DD4B4; select.direction.test.tsx C0B475662D8291C0C0D20104F3E11833D099890C37A14E3C4171A91B90582D0B; useInputAdornmentPadding.ts D8A624EBD75D92665E93146EA46DD457BD3CF06D75A911E074774CDA9FE55930.
- Receipt: E:\codex-state\native-api-ui-sharkey-input-select-focused-20261023T024556Z\qualification.json SHA256 6F6C7AC07CA95DB618A204D03E2EDC4CE1D6B4A7E96CB21021BE666732E432E8. This is focused input/select evidence only. The prior combined receipt still has six existing original-contract failures; global FE release qualification and immutable social-a/social-b rollout remain outstanding.
- Ledger disposition remains native_clock_input_select_geometry_qualification_open; the aggregate tally stays 1,368 dispositioned / 44 open-revalidation / 1,412 total. No product source, changelog, build artifact, or live node changed in this qualification.



## Funkwhale input affix shared-owner focused current-source requalification - 2026-10-23

- The five-file native comparison remains unchanged: Unfathomably has no animated overflow fade to remove. Re-ran the shared input owner tests against the current input helper/test hashes: Node v26.12.1, Vitest 5.0.3, two files, 24/24 passing.
- input.tsx, input.test.tsx and useInputAdornmentPadding.ts hashes are pinned in the current-source receipt above. This confirms the focused shared input owner only; it does not requalify the real-browser measurements against this changed helper or the consolidated FE release.
- Receipt: E:\codex-state\native-api-ui-sharkey-input-select-focused-20261023T024556Z\qualification.json SHA256 6F6C7AC07CA95DB618A204D03E2EDC4CE1D6B4A7E96CB21021BE666732E432E8.
- Keep the exact row native_input_affix_geometry_qualification_open until current-source browser geometry, consolidated FE release qualification and immutable social-a/social-b rollout are verified. Native API/UI tally remains 1,368 / 44 / 1,412. No product source or changelog changed.



## Funkwhale server facts workflow focused current-source qualification - 2026-10-23

- Re-ran the current server-facts and routing tests for funkwhale/funkwhale@3d2c8aa895b001f57baabf20d59c37b4cb153c35 on Node v26.12.1 and Vitest 5.0.3. Two files passed with 22 tests; the one-worker run took 6.17 seconds.
- Current source/test hashes remained unchanged: index.tsx DAF3B9BA12D797A02ED6AEC7460550E4BD2370A4AC0D3E698B46EE5F4659227D; server-facts.tsx 687CD01F90AB22C0363934C5C3ACB8F5DCBC20F6AFDFEC8631362D4AEF257356; server-facts.test.tsx 0DD0D20EDBF5D87F440A182BF8542BACC3A2411B92DED338E8F0CE8CF709BDF8; server-facts-routing.test.ts B30724BB80D87EB58538D6D3E9F5AC330AB72216BED8B827ED7C3D74581B2816.
- Receipt: E:\codex-state\native-api-ui-funkwhale-server-facts-focused-20261023T024908Z\qualification.json SHA256 45356D02BA3DCF057AD4BEE090DB7D588874FB826B0084187226D06DDAFCB7AA. This is source-test evidence only; it does not replace the existing strict lint scope or the outstanding consolidated browser/build/deployment gates.
- Ledger disposition remains native_public_server_facts_workflow_qualification_open; aggregate tally stays 1,368 / 44 / 1,412. No product source, changelog, build artifact, or live node changed in this qualification.



## Mastodon column header scroll focused current-source qualification - 2026-10-23

- Re-ran current column, column-scroll and scroll-column-to-top tests for mastodon/mastodon@07e58b141049f5d5e58de1f16e1ab3419c21311a on Node v26.12.1 and Vitest 5.0.3. Three files passed with 16 tests; the one-worker run took 17.71 seconds.
- Current source/test hashes remained unchanged: column.tsx E52F7E7E33A24F418A4BF9EEED97C1606E808FBFB529114FC51D2A160566BA1A; column.test.tsx 8F45C6C3494F55FFEE74BB80BBECB95A112A994F1CA0006220EDA95BBE71450B; column-scroll.test.tsx E7B0501AEECD1638BFC7079233E738EC6FDB7A42CD82185E23B64B54CEDF776A; scroll-column-to-top.ts 6F13947131D57F41C1A6ACED5D39D54674B94702EA8DCBE7D5927589746E3834; scroll-column-to-top.test.ts DEB807B8CD4E6180696DC2A74810711379DDDD2F19545E89297BC22D96ED52CA.
- Receipt: E:\codex-state\native-api-ui-mastodon-column-scroll-focused-20261023T025004Z\qualification.json SHA256 D42B4853BF80B3282F8EAEF58A81D79ED5EC7AED017C00B206B4382D10C49A5E. This is focused unit-test evidence; keyboard activation, browser layout and every-page soak remain open.
- Ledger disposition remains native_column_header_scroll_qualification_pending; aggregate tally stays 1,368 / 44 / 1,412. No product source, changelog, build artifact, or live node changed in this qualification.


## Native API/UI Discourse image decoder child-process denial revalidation - 2026-10-23

- Revalidated Discourse commit `1470aec65a9c9d11489e8c2fead981fc9965b441` against the current canonical BE media command path. Linux decoder work runs through the bubblewrap/seccomp helper, which denies child process creation. The trusted installed image/transform drivers launch separately filtered codecs; uploaded lookalike drivers receive no exception.
- `test/pleroma/helpers/media_readonly_sandbox_test.exs` passed 30 tests on the isolated Midcom runner. The source hashes, full focused-test log hash, and exact implementation mapping are recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AC.md`.
- Updated the exact Native API/UI ledger row to `native_media_child_process_denial_implemented_linux_sandbox_qualified_closed`. The tally moves from 1,368 dispositioned / 44 open-revalidation to 1,369 / 43 / 1,412 total. The BE changelog already records child denial; no duplicate entry was added.
- Full BE qualification remains open: attempt 4 passed 12,604/12,623, failed 19, and used OTP 29.0 while the checkout pins 29.1.1. No product source or live node changed in this candidate review.
## Native API/UI Discourse chat-send/cache ownership revalidation - 2026-10-23

- Revalidated Discourse commit `a18e8ffbe6d577fdae6a054256dac71462186a47` for candidates `native-api-ui-004` and `native-api-ui-021`. The local composer claims submission synchronously before mutation and the query/cache owner settles only its request-owned optimistic message.
- The isolated FE run passed all 36 focused tests across the lifecycle, query-ownership, and cache files. Canonical source hashes match the capture; the FE `CHANGELOG.md` already records the behavior at lines 1102-1103.
- Updated the exact ledger row to `native_chat_submission_and_cache_ownership_focused_qualified_release_pending`. The tally moves from 1,369 dispositioned / 43 open-revalidation to 1,370 / 42 / 1,412 total. Review evidence and source hashes are in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AD.md`.
- FE strict release qualification remains pending because the available Node is 24.16.0 and the FE pins 26.12.1. This focused result does not qualify a full FE release. No FE/BE product source, build artifact, or live node changed in this batch.
## Native API/UI Funkwhale server facts current-source requalification - 2026-10-23

- Revalidated `funkwhale/funkwhale@3d2c8aa895b001f57baabf20d59c37b4cb153c35` against the retained native comparison in `UPSTREAM_MATRIX_NATIVE_SERVER_FACTS_2026-10-05.md`. Current server-information tests passed 22/22 on pinned Node 26.12.1; their four source/test hashes still match canonical FE.
- The later FE capture includes the current About page, native source-item card and test, and `useInstance.ts` at exact canonical hashes. Its full suite passed 3,942 tests across 485 files and the production build completed. Strict ended with exit 1 at `deps:check` on host Node 24.16.0; the FE pins 26.12.1. The current FE changelog now includes the server-information workflow.
- Updated the exact row to `native_public_server_facts_workflow_focused_qualified_release_pending`. The tally moves from 1,370 dispositioned / 42 open-revalidation to 1,371 / 41 / 1,412 total. Candidate-specific focused qualification is recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AE.md`; consolidated browser and immutable deployment qualification remain open.
- No application source or live node changed in this revalidation.
## Native API/UI Gancio named-key assessment reconciliation - 2026-10-23

- Reconciled `les/gancio@311f583d87bb639c5386712bd5c52d03e1cad5b8`: the terminal legacy key-URL suffix repair passed 74 scoped tests (7 regressions plus 67 controls), formatting, and warnings-as-errors compilation. The later exact named-key, shared-key, and rotation assessment completed source qualification with 557 passing cases and zero failures/exclusions.
- The exact row is now `local_key_url_boundary_qualified_exact_key_assessment_complete_release_pending`. The tally moves from 1,371 dispositioned / 41 open-revalidation to 1,372 / 40 / 1,412 total. Batch evidence is in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AF.md`.
- The BE `changelog.txt` and `CHANGELOG.md` now record terminal-suffix normalization. The final BE release gate remains open: the refreshed suite reported 19 failures and ran OTP 29.0 while the checkout pins 29.1.1; the QA capture also predates a separate current ML-DSA size-bound change in `Pleroma.Keys`.
- No application source or live node changed in this reconciliation.

## Native API/UI Funkwhale input-affix current-source browser qualification - 2026-10-23

- Revalidated `funkwhale/funkwhale@6a7835ff6b848d99fb69f0cdb7e99d2a89029bff`, candidates 083/084. Current `input.tsx`, `input.test.tsx`, and `useInputAdornmentPadding.ts` hashes match the FE QA capture and focused receipt.
- Focused input/select tests passed 24/24 on Node v26.12.1 and Vitest 5.0.3. Microsoft Edge 155.0.4283.62 passed 9 LTR/RTL CSS geometry scenarios with 10 adornment measurements and no failures. Text clearance was 9px in every case against the 8px minimum. Browser receipt SHA256 `51128CD2FCB0282B5126A2D6EBCD85BE7944C16B68057918820696276421B086`; hook behavior is covered by the focused unit run.
- Updated the exact row to `native_input_affix_geometry_focused_qualified_release_pending`. The selected Native API/UI tally moves from 1,372 dispositioned / 40 open-revalidation to 1,373 / 39 / 1,412 total. Candidate evidence is in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AG.md`.
- The existing FE `CHANGELOG.md` entry covers measured input affixes. Its live hash is `CA234E695992D76B444493CFBBF25E3D0437C3BE884903732ACBDCA626CC01DF`, while the earlier FE QA capture has `FE428C26DDB75BF54384937AAF5F09FE0AA820FC142E1C0B78ECA88AD8BB2978`; preserve the newer shared-owner file and include it in the next current-source capture. FE strict remains pending because the host used Node 24.16.0 rather than the pinned 26.12.1. No product source or live node changed in this candidate review.


## Native API/UI Mastodon direct-message redesigned-header counterpart assessment - 2026-10-23

- Reviewed Mastodon `f0c4e511da63989fa4c4209885b03f2d2a4f61d3`. Its exact patch changes only the Mastodon redesigned status header and English message catalog to show the first non-self recipient for an outgoing direct post, guard empty mentions, and clamp the remaining-recipient count.
- Current FE has no `StatusRedesignHeader`, `to You`/`message_to_me` header, or `mentions.length - 1` recipient count. Native conversation rows pass the latest status ID to `StatusContainer`; `otherAccounts` is unused; status author and reply-context components do not reproduce the Mastodon header. The source comparison is in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AH.md`.
- Updated the exact row to `foreign_mastodon_redesigned_status_header_no_native_counterpart_closed`. The selected Native API/UI tally moves from 1,373 / 39 to 1,374 / 38 / 1,412. The selected open cohort now has 38 rows covering 58 distinct candidate markers. No product source, changelog, or live node changed.

## Native API/UI Mitra remote group profile retention comparison - 2026-10-23

- Reviewed `silverpill/mitra@36617bff64cf1eda63a4e2fcc5d875e68e65eb8b`. Mitra has an explicit `objects.group_id`; Unfathomably stores group references in object JSONB. Ingestion tests confirm group actors from `attributedTo` and `target` persist in `object.data["audience"]`.
- Existing retention checks cover non-Tombstone `actor`, `attributedTo`, `owner`, and `audience` references, with scalar and embedded forms. The current regression file also exercises Group profiles across all four fields and a late resource arrival. The source hashes match the refreshed BE QA capture.
- Updated the exact ledger row to `native_remote_group_profile_retention_existing_jsonb_coverage_closed`. No native source or changelog change is needed. The previous checkpoint recorded 1,374 dispositioned and 38 open rows in the selected 1,412-row cohort; this disposition advances that tally by one. The distinct open marker total remains 58 because candidate marker `native-api-ui-091` is also attached to another open ledger row.
- Full BE suite qualification remains open: the captured run passed 12,604/12,623, failed 19, excluded 107, and used OTP 29.0 against the 29.1.1 project pin. This review did not claim a candidate-only test pass or release readiness. Review evidence is in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AI.md`.
## Native API/UI NeoDB search reconciliation dependency assessment - 2026-10-23

- Completed the remaining source-owner comparison for `neodb-social/neodb@386c79a6812fa235d30ee8c22b6970f98cad3b6d`. The native bounded Meilisearch worker already reconciles missing and ineligible post documents and preserves deletion/recovery state. NeoDB's merged catalogue rows and credited-person documents have no matching native owner.
- Updated the exact ledger row to `native_search_reconciliation_implemented_foreign_catalogue_dependencies_no_native_owner_closed`. Marker `native-api-ui-092` was unique to this row; marker 091 remains attached to other open rows. The selected tally moves from 1,375 dispositioned / 37 open to 1,376 / 36 of 1,412, covering 57 distinct open markers.
- Current native implementation and test files match the refreshed BE capture. Earlier scoped evidence recorded 45 checkpoint/API/task regressions; the broader 59- and 71-case receipts overlap. The refreshed full BE suite remains non-green at 12,604/12,623 passed, 19 failures and 107 excluded on OTP 29.0 versus pinned 29.1.1.
- `CHANGELOG.md` already records historical search cleanup. Canonical `changelog.txt` synchronization and current final-release/live verification remain pending. No product source, test, or live node changed in this assessment. Details and hashes are in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AJ.md`.
## Native API/UI NeoDB preview persistence comparison - 2026-10-23

- Reviewed NeoDB `71321cc81b60af577007c378b148e9cd03744b3f`. Native JSONB preview persistence already validates decoded fields, preserves valid URL bytes, normalizes optional dimensions and rejects unsafe identifiers; foreign column-width and tracking rewrites have no native storage counterpart.
- Updated the exact row to `native_preview_persistence_existing_native_owner_comparison_closed_release_pending`. The existing scoped receipt records 63/63 tests and 50 regression cases, but its `card.ex` source predates the current source. Current relevant files match refreshed BE capture `unfathomably-be-qa-refresh-20261023T080721Z-r5`; no candidate-only rerun was made.
- The refreshed BE suite remains globally non-green at 12,604/12,623 passed, 19 failures, 107 excluded, OTP 29.0 versus pinned 29.1.1. Global release qualification remains open.
- Selected tally moves from 1,376 dispositioned / 36 open to 1,377 / 35 of 1,412. The distinct open marker count remains 57 because `native-api-ui-093` is also referenced by another open row. Review evidence and exact source hashes are in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AK.md`.
- No product source, test, changelog, build artifact, or live node changed in this comparison. Final BE/FE changelog synchronization and current release/deployment qualification remain outstanding.
## Native API/UI NeoDB podcast duration comparison - 2026-10-23

- Reviewed NeoDB `1ef3b31c111265d0f85f028e398acee539f17d2c`. Existing `RssMedia` accepts positive bounded seconds and safe audio enclosures, emits ActivityStreams `PT...S`, and leaves playable entries intact when timing is unknown. Current source-item refresh keeps legacy identity and does not duplicate episode `Create` activities.
- Updated the exact row to `native_podcast_materialization_existing_native_owner_comparison_closed_release_pending`. The prior 58/58 scoped receipt is retained, with its source-version boundary documented; current BE source and test files match refreshed capture r5. The current FE adapter normalizes both catalogue seconds and ActivityStreams duration without dropping audio on unknown timing. No current candidate-only rerun was made.
- Refreshed BE suite remains non-green at 12,604/12,623 passed, 19 failures, 107 excluded, on OTP 29.0 versus pinned 29.1.1. Earlier FE full capture passed 3,942 tests and built, while strict dependency validation used Node 24.16.0 rather than pinned 26.12.1. Global release qualification remains open.
- Selected tally advances from 1,377 dispositioned / 35 open to 1,378 / 34 of 1,412; distinct open candidate markers decrease 57 to 56 because marker `native-api-ui-094` was unique among current open rows. Review evidence and hashes are in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AL.md`.
- BE and FE `CHANGELOG.md` already cover playable RSS/Atom enclosures and duration handling. Final task-level `changelog.txt` synchronization and social-b then social-a rollout remain pending. No product source, test, build artifact, or live node changed.
## Native API/UI NeoDB indexed-reference and book-shelf boundary repairs - 2026-10-23

- Reviewed NeoDB commits `61cc6d7169f2b698fc7fb53b9e9a67ca796a5fc1` and `ab72b6521070f9c73c92f2002ddf3996937f217e`. Native changes now guard byte-bounded ActivityPub B-tree references and terminal PostgreSQL class-22 errors, and validate book-shelf URIs before indexed queries while dropping unsafe presentation text before JSONB storage.
- Updated ledger rows 565 and 566 with evidence-backed `qualification_open` dispositions. The focused BE invocation stalled before test cases, so neither row is counted closed. Review, source hashes, and retained patch details are in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AM.md`.
- The refreshed BE capture contains the shared-owner `group_cursor_scope_test.exs` at SHA256 `32272920AA48F98169279C136F18CD2710F54B4862304B0E5F1BD1158A378D8D`, matching the canonical source. The full capture passed 12,604/12,623, failed 19, excluded 107, and used OTP 29.0 against the pinned 29.1.1; candidate source changes postdate that capture.
- No BE/FE changelog or live node was changed in this review. Final candidate qualification and release synchronization remain pending.
## Native API/UI NeoDB remote pin batching comparison - 2026-10-23

- Reviewed NeoDB `21f0b6c54f9789c90c493e6efc68c3db7762f0cd`. Existing native hydration batches cached-object availability and missing fetch scheduling. The actor collection worker commits only complete bounded snapshots under a locked authority recheck, clears authoritative empty snapshots, preserves state on incomplete/oversized collections, and retains timestamps for unchanged pins.
- Updated ledger row 569 to `remote_pin_native_batched_lookup_and_authoritative_snapshot_existing_owner_closed_release_pending`. The relevant source and test files match BE capture r5; this is an existing-owner source comparison, not a candidate-specific test pass. Review details are in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AN.md`.
- Marker `native-api-ui-008` remains represented by another open ledger row. Global BE release qualification remains pending; no product source, changelog, build artifact, or live node changed.
## Native API/UI NeoDB collection-member batch lookup comparison - 2026-10-23

- Reviewed NeoDB `431106f301752d9f9d83e4535fc0767738111048`. The patch batches relational catalogue URL resolution during collection/shelf sync and does not alter the wire protocol or add full snapshots, Add/Remove delivery, or remote page fetching.
- Updated ledger row 570 to `native_read_only_collection_projection_batched_resolution_existing_owner_closed_release_pending`. The native received-collection projection already batches catalogue resolution; related source/test hashes match capture r5. Durable remote collection synchronization remains a distinct feature and is not claimed by this disposition. Review: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AO.md`.
- Global BE release qualification remains pending. No product source, changelog, build artifact, or live node changed.
## Native API/UI NeoDB hashtag batch-upsert comparison - 2026-10-23

- Reviewed NeoDB `0f2b4dc9a1b45f46f641afe8374a98f9254b2450`. Native ActivityPub object creation already batches canonical optional hashtag names through a transactional insert/association path with stable locking, malformed-entry isolation, deduplication, and empty-input avoidance. The upstream maximum-length truncation is not applied to native names.
- Updated ledger row 571 to `native_transactional_hashtag_batch_existing_owner_closed_release_pending`. Current source and regression-test hashes match capture r5; no candidate-specific test result is claimed. Review: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AP.md`.
- Global BE release qualification remains pending. No product source, changelog, build artifact, or live node changed.
## Native API/UI revalidation queue checkpoint - 2026-10-23

- From the last reconciled 1,378 dispositioned / 34 open-revalidation view of the 1,412-row ledger, the exact NeoDB owners at rows 569, 570, and 571 now have closed source-comparison dispositions. The reconciled view advances to 1,381 dispositioned / 31 open-revalidation / 1,412 total. These are row-level dispositions; raw terminal suffix counts do not select this queue.
- `native-api-ui-008` remains represented by another open ledger row. NeoDB rows 565 and 566 remain qualification-open because their candidate tests did not reach cases. Release qualification, canonical changelog synchronization, and HA deployment remain pending.
## Native API/UI NeoDB legacy catalogue metadata and retention assessment - 2026-10-23

- Reviewed NeoDB `f3aa15b0b4dc7217a6229abb703e3c8f0c0272a3`. Bounded read-time recovery already handles the legacy display format while preserving raw signed ActivityPub data. The peer's relational catalogue backfill, optional orphan deletion, and archive importer failure handling have no matching native data owner; no migration is justified against URI-keyed shelves or signed object rows.
- Updated ledger row 573 to `native_legacy_text_read_recovery_no_catalogue_backfill_owner_closed_release_pending`. Current decoder/object source and tests match capture r5; no candidate-specific test pass or durable migration is claimed. Review: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AQ.md`.
- The reconciled Native API/UI tally advances from 1,381 dispositioned / 31 open-revalidation to 1,382 / 30 / 1,412 total. Global BE release qualification remains pending; no product source, changelog, build artifact, or live node changed.
## Native API/UI NeoDB item-post SQL visibility and dedup comparison - 2026-10-23

- Reviewed NeoDB `0be801c7e7476aa4eb551bff8359bbfcc4de8688`. It rewrites existing item-post and link-timeline queries from Typesense to SQL; it adds no API route. Native cultural discovery already has a SQL owner with public Create eligibility, canonical object deduplication before pagination, and block filtering before page selection. The native BE has no matching item-specific endpoint.
- Updated ledger row 575 to `native_cultural_feed_sql_visibility_and_dedup_existing_owner_no_item_endpoint_closed_release_pending`. Relevant source and test files match capture r5; no candidate-specific run is claimed. Review: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AR.md`.
- The reconciled Native API/UI tally advances from 1,382 dispositioned / 30 open-revalidation to 1,383 / 29 / 1,412 total. Global BE release qualification remains pending; no product source, changelog, build artifact, or live node changed.

## Native API/UI NeoDB timeline and notification author handles - 2026-10-23

- Reviewed NeoDB `3a3a07c5c918d4ba0cb64d2ced935e09e0b88235`. Native FE already exposes display names and protocol addresses in status-backed timeline account headers, visible protocol-appropriate action actors in notifications, and cached NeoDB reviewer/collection bylines with an older-response fallback. Existing tests distinguish notification actors from original post authors, same-name accounts, protocol addresses, and catalogue credits.
- Updated ledger row 577 to `native_actor_identity_existing_account_headers_and_actor_disambiguation_closed_release_pending`. Relevant FE source and regression-test hashes match the refreshed capture. The captured FE suite reported 3,942 tests across 485 files and a successful production build; strict dependency validation remains open because the host used Node 24.16.0 instead of the pinned 26.12.1. This is an existing-owner comparison, not a candidate-only test claim. Review and hashes: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AS.md`.
- The reconciled Native API/UI tally advances from 1,383 dispositioned / 29 open-revalidation to 1,384 / 28 / 1,412 total. Global BE release qualification remains non-green at 12,604/12,623 passed, 19 failures, and 107 excluded on OTP 29.0 versus pinned 29.1.1. Canonical changelog synchronization and HA rollout remain pending. No product source, changelog, build artifact, or live node changed.

## Native API/UI NeoDB catalogue card presentation comparison - 2026-10-23

- Reviewed NeoDB `9a442fe15cf158b55e56912a492be7e0d101ec50`, which changes site-specific catalogue card markup and SCSS but adds no API behavior. Native FE already uses its own responsive theme-based card layout and displays catalogue covers, type/date/source, title, scaled review score, community average/count, and collection state; null checks preserve valid zero scores. The upstream two-column `minmax(0, 1fr)` rule has no direct equivalent in the stacked native cultural card.
- Updated ledger row 579 to `native_catalogue_semantic_presentation_existing_owner_closed_release_pending`. Five relevant FE source/test files match the refreshed capture byte-for-byte. Review and SHA details are in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AT.md`.
- The reconciled Native API/UI tally advances from 1,384 dispositioned / 28 open-revalidation to 1,385 / 27 / 1,412 total. The full FE capture reports 3,942 tests across 485 files and a successful production build, but provides no browser layout/interaction receipt; strict dependency validation also remains open on the Node version mismatch. Global BE release qualification remains non-green. No product source, changelog, build artifact, or live node changed.

## Native API/UI Pixelfed partial-status hashtag boundary - 2026-10-23

- Reviewed Pixelfed `d2435551fd62b1139facdd79dc590f18f862ad1c`, which filters incomplete account/status arrays and blocked or media-less results. The native hashtag route uses typed database activities, passes block/mute context to its public ActivityPub query, and supports media-only filtering; the status serializer drops records without a resolvable author. FE status selectors wait for complete authors and original boosted posts, while standalone native catalogue records remain available during hydration fallback.
- Updated ledger row 724 to `native_partial_status_timeline_visibility_and_readiness_existing_owner_closed_release_pending`. Current relevant BE and FE source/test files match their refreshed captures. Full source hashes and the exact behavior comparison are recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AU.md`.
- The reconciled Native API/UI tally advances from 1,385 dispositioned / 27 open-revalidation to 1,386 / 26 / 1,412 total. The BE r5 capture remains non-green at 12,604/12,623 passed, 19 failures and 107 excluded on OTP 29.0 versus pinned 29.1.1. The FE aggregate tests/build passed; strict dependency and browser qualification remain open. No product source, changelog, build artifact, or live node changed.

## Native API/UI Pixelfed media migration source-retention comparison - 2026-10-23

- Reviewed Pixelfed `678e56a17950920fdf77df6e2c1608bb39c73d3f` and `3b758dfeacf3f1646fdcfae088462e5f2f828737`. The native local migration traverses regular leaves across flat, UUID and hash-sharded paths, uploads before cleanup, and removes only the same acknowledged source file after identity and digest checks. It does not delete parent directories; failed transfers, replacement races, reserved recovery paths, symlinks and filesystem-root aliases have regression coverage.
- Updated rows 746 and 748 to `native_media_migration_commit_ack_and_source_preservation_existing_owner_closed_release_pending` and `native_media_cleanup_leaf_scope_and_nested_tree_preservation_existing_owner_closed_release_pending`. The current implementation and six regression files match BE capture r5. Prior focused migration checks are recorded as passing and were not rerun in this review. Details and source hashes: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AV.md`.
- The reconciled Native API/UI tally advances from 1,386 dispositioned / 26 open-revalidation to 1,388 / 24 / 1,412 total. The BE capture remains globally non-green at 12,604/12,623 passed, 19 failures and 107 excluded on OTP 29.0 versus pinned 29.1.1, so consolidated release and HA rollout remain pending. No live media, product source, changelog, build artifact, or live node changed.

## Native API/UI Pixelfed media reuse source-verification comparison - 2026-10-23

- Reviewed Pixelfed `94b2b6fd714c7ad427e88d56a358c9d2f220c82d` and `a311652f19fe6dde8ddc4f827b52474d774665aa`. Native `LocalStore` compares every byte for an existing destination; local migration hashes current source bytes and verifies the acknowledged copy before optional cleanup. It does not trust existence, equal size, or a stale original upload digest.
- Row 807's source-present verification has native byte-validation coverage. Its absent-source cloud URL-rewrite resume path has no direct native owner because local migration does not rewrite cloud URLs or adopt a missing-source destination. Row 902's current-byte validation is covered more strictly than the upstream size-only check. Prior focused receipts remain recorded; this review did not rerun tests. Source hashes match BE capture r5.
- Updated rows 807 and 902 to `native_media_source_present_bytes_verified_absent_source_url_rewrite_no_native_owner_closed_release_pending` and `native_media_reuse_current_byte_digest_not_stale_upload_hash_closed_release_pending`. The reconciled Native API/UI tally advances from 1,388 dispositioned / 24 open-revalidation to 1,390 / 22 / 1,412 total. The refreshed BE capture remains non-green at 12,604/12,623 passed, 19 failures and 107 excluded on OTP 29.0 versus pinned 29.1.1. Review and exact source hashes: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AW.md`.
- Global BE/FE qualification, canonical changelog synchronization, and social-b then social-a deployment remain open. No product source, changelog, build artifact, or live node changed.

## Native API/UI Pixelfed scheduled media-move comparison - 2026-10-23

- Reviewed Pixelfed `3c9a8d22fe80de5261636c3f097603ba30a3baa0`; its verified primary diff SHA256 is `e0ee393240d6b72d85ac2c86b7195696a72f7179475da784312091e81b3feb19`. Pixelfed adds one-server and overlap guards to a scheduled local-to-cloud migration.
- Native uploads have no scheduled local-to-cloud migration. They use an explicit operator command against a node's configured local root; HA instructions require coordinating both nodes and pausing replication before destructive cleanup. One-server scheduling would not cover both local roots. The scheduler change has no direct native scheduled-job owner; the separate cluster-wide destructive-coordination gap remains open.
- Updated row 855 to `native_operator_migration_per_replica_no_scheduled_cloud_move_no_port_closed_release_pending`. The source, test, and operator-document hashes match BE capture r5; no tests were rerun. The tracked Native API/UI tally advances from 1,390 dispositioned / 22 open-revalidation to 1,391 / 21 / 1,412 total. Review: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AX.md`.
- The refreshed BE capture remains non-green at 12,604/12,623 passed, 19 failures and 107 excluded on OTP 29.0 versus pinned 29.1.1. Global BE/FE qualification, changelog synchronization, and HA deployment remain open. No product source, changelog, build artifact, or live node changed.

## Native API/UI Pixelfed local sensitivity lock revalidation - 2026-10-23

- Revalidated Pixelfed `785630f60d6f043e719e5f14672d08ae38fae9ee` against its exact primary diff (SHA256 `9a3f0bcc76b38935d558080f4d035a8f18a7a8a09a3926d0b839630fd296197d`). Native object updates preserve the local warning override on the exact object, keep it outside signed data, and recheck it under the object lock. Historical backfill resolves Create aliases and the latest explicit exact-object moderation decision.
- Current object, updater, API, migration, and regression-file hashes match BE capture r5. Full-suite attempt 4 includes the untagged sensitive-overlay tests; none of its 19 failed test names belongs to this owner. The capture remains globally non-green at 12,604/12,623 passed, 19 failures and 107 excluded on OTP 29.0 versus pinned 29.1.1.
- Updated row 912 to `native_local_sensitive_overlay_current_source_qualified_release_pending`. The tracked Native API/UI tally advances from 1,391 dispositioned / 21 open-revalidation to 1,392 / 20 / 1,412 total. Candidate source/release qualification remain separated; review and exact hashes: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AY.md`.
- BE `CHANGELOG.md` already records this behavior; a matching concise entry is now in the working-tree `changelog.txt` (SHA256 `f6a7884ed28fc93ff1c27d5fbb8689eb898f216ec56327e898b2e29552e1e95b`). The text file is not in capture r5. FE `public/changelog.txt` matches its capture, but FE `CHANGELOG.md` does not. Final changelog/source capture and social-b then social-a deployment remain open. No product source, build artifact, or live node changed.


## Native API/UI NeoDB indexed-reference and book-shelf current-source qualification - 2026-10-23

The r4 BE source capture includes the current shared group cursor test at SHA256 32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d. The focused invocation passed 102/102 cases across book-shelf storage, decoded ActivityPub storage and indexed-reference handling, and the shared cursor test. It used OTP 29.0.3, below the pinned OTP 29.1.1, so this is scoped qualification only.

Ledger row 565 advanced from qualification-open to current-source-scoped-qualified with release pending. Row 566 remains qualification-open because its catalogue, scraped-data, and API size-budget mapping is not yet discharged; the changed book-shelf and decoded-storage scope passed.

The selected API/UI revalidation tally moves from 1,392 dispositioned / 20 open to 1,393 / 19 of the same 1,412-row window. This is not a deduplicated unique-commit count. Global BE/FE qualification, changelog synchronization, and social-b then social-a rollout remain pending.


## Native API/UI NeoDB catalogue string safety - 2026-10-23

- Re-reviewed NeoDB `ab72b6521070f9c73c92f2002ddf3996937f217e`. Native decoded ActivityPub storage already rejects unsafe JSON text while preserving authenticated bytes; book-shelf URI and presentation boundaries retain their indexed-column protections. NativeCatalog now rejects NUL-containing provider strings, with regression coverage for the candidate title and artist, album, and genre fields.
- The refreshed r4 source plus the two-file NativeCatalog overlay passed formatter validation and 117 focused cases, including the selected shared group-cursor test. Receipt: `E:\codex-state\unfathomably-be-neodb-scoped-20261023T134733Z-r4\r4-delta-qualification-receipt.json` (SHA256 `859cee4913cc1f2fa4232b90e918ad7277bae98ccf33b6383c143c39bf574d56`). The isolated runtime was OTP 29.0.3, below the project pin 29.1.1.
- Ledger row 566 now records scoped current-source qualification. NeoDB's collection, review, and note request limits have no one-to-one native field; native API paths retain their distinct contracts. The tracked Native API/UI tally advances from 1,393 dispositioned / 19 open-revalidation to 1,394 / 18 / 1,412 total. This count is a ledger-view tally, not a deduplicated unique-commit count.
- Global BE/FE qualification, canonical changelog synchronization, and social-b then social-a deployment remain pending. This batch changed BE source and evidence only; it did not change changelogs or live nodes.


## Native API/UI Pixelfed curated collection ordering qualification - 2026-10-23

- Re-reviewed Pixelfed `f617744851ff98899025117a97fb0f8ea712703c` against its fixed primary diff SHA256 `a7d5de84da2a572170c4dfc02eb12e15b315d36b59049a6a7862da070b00b4f6`. Native `FederatedTargetCuration` uses explicit sparse positions with a permanent-ID tie-breaker; deletion preserves the remaining order. Book-shelf ordering remains a separate contract.
- The current BE source and regression test match the r4 source capture. Formatter validation passed and the focused PostgreSQL test passed 4/4 cases for manual order, deletion, and equal-position/equal-timestamp ties. Review: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_AZ.md`; qualification receipt SHA256 `ea8195db9a9bfdf4ec11c2e51336892a2de7299416623cb5b72ad254481223e3`.
- Updated the exact ledger row to `native_curated_collection_order_current_source_scoped_qualified_release_pending`. The tracked Native API/UI revalidation tally advances from 1,394 dispositioned / 18 open-revalidation to 1,395 / 17 / 1,412 total. Raw disposition suffix counts do not select this revalidation queue.
- The runner used OTP 29.0.3, below the project pin 29.1.1, so full BE release qualification, changelog synchronization, and social-b then social-a rollout remain pending. No product source, changelog, build artifact, or live node changed in this qualification step.


## Native API/UI Hollo archive-approval index qualification - 2026-10-23

- Re-reviewed Hollo `52b4e6aa6c445355c76bdd9868a6eb634ee6e07a` against its fixed primary diff. The native migration adds a guarded concurrent index for the missing `post_archive_imports.approved_by_id` foreign-key prefix, including invalid-index recovery and session-bound restoration. The earlier read-only writer audit estimated zero rows in this table, so no present-day stall is claimed.
- Current-source formatter validation passed and the migration-session suite passed 15/15 cases. It uses a bounded catalog double; no production DDL or live schema change occurred. Review: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BA.md`; receipt SHA256 `4d9216fc05b77430bce958fbe70ef6359c9acefa5dfdbf80be92ad7c895518c3`.
- Updated the exact ledger row to `native_archive_approver_fk_concurrent_index_current_source_scoped_qualified_release_pending`. The tracked Native API/UI revalidation tally advances from 1,395 dispositioned / 17 open-revalidation to 1,396 / 16 / 1,412 total. Raw disposition suffix counts do not select this revalidation queue.
- The isolated runner used OTP 29.0.3 below the project pin 29.1.1. Global BE/FE release qualification, live schema verification, changelog synchronization, and social-b then social-a rollout remain pending.


## Native API/UI Pixelfed delivery-state serialization qualification - 2026-10-23

- Re-reviewed Pixelfed `1975cba5fc3477918e196bea2acab0a937ec8a10`. Native delivery success clears failure state from the authoritative endpoint row, while concurrent failures and delayed reachability probes merge against current database state instead of restoring a stale snapshot.
- Four targeted PostgreSQL regressions passed, along with formatting. The current `Instance` source and test match the r4 capture. Review: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BB.md`; receipt SHA256 `c48f9459001d1cddf9f9fc204d5d6f98198bafe1fd53f06a0d89345827a42d29`.
- Updated the exact ledger row to `native_ha_delivery_state_current_source_scoped_qualified_release_pending`. The tracked Native API/UI revalidation tally advances from 1,396 dispositioned / 16 open-revalidation to 1,397 / 15 / 1,412 total. Raw disposition suffix counts do not select this revalidation queue.
- This runner used OTP 29.0.3 below the project pin 29.1.1. Cross-node HA verification, global BE/FE release checks, changelog synchronization, and social-b then social-a rollout remain pending.


## Native API/UI Ghost ActivityPub actor-profile identity qualification - 2026-10-23

- Re-reviewed Ghost ActivityPub `7291ab1bbaef427fcedc6c8c77434ca9396d414e`. Current ActorProfile classification is shared by UpdateValidator and SideEffects, with ownership rechecked before mutation. The captured regressions cover recognized actor types, type arrays, specialized actor/content classification, persisted partial Library actors, and preservation of owned Note/Article/Event updates.
- Formatting passed. The focused current-source command exited 0 and reported 83 passing tests. Its trailing `0 tests` summary is the empty exit-time autorun documented in `test/test_helper.exs` when `UNFATHOMABLY_QUALIFICATION_REPORT` is unset. Review: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BC.md`; receipt SHA256 `ab918ef9d5fbb3af3f77da5701da71139fd5b64f055d82680a37f6598eee6dcf`.
- Updated the exact ledger row to `native_actor_profile_identity_current_source_scoped_qualified_release_pending`. The tracked Native API/UI revalidation tally advances from 1,397 dispositioned / 15 open-revalidation to 1,398 / 14 / 1,412 total. Raw disposition suffix counts do not select this revalidation queue.
- The isolated runner used OTP 29.0.3 below the project pin 29.1.1. Global BE/FE release qualification, cross-node HA verification, changelog synchronization, and social-b then social-a rollout remain pending.


## Native API/UI Discourse category-chat audience comparison - 2026-10-23

- Re-reviewed Discourse `ba74bb404ab4439f5b1f0204e848d62099db8ae1` against the exact official diff SHA256 `cd5739434ff61a0f095fcb99ae80505cbe75766997dce7342714a7c6895c3e2e`. The patch adds category-chat recipient intersection at publication and MessageBus group lookup.
- Native Pleroma has no category-chat channel or category-specific chat permission groups. Per-user chat topics use `read:chats` and recipient-bound references; status audience is checked separately at render. The current-source four-file stream-scope and audience invocation passed 86 tests, and formatter validation passed. Review: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BD.md`; receipt SHA256 `4177829b9b44c7bf6a310647fd064ad934b4424b26d6efd1ac71b1b766299b1e`.
- Updated the exact row to `native_category_chat_no_native_surface_current_stream_scope_scoped_qualified_release_pending`. The tracked Native API/UI revalidation tally advances from 1,398 dispositioned / 14 open-revalidation to 1,399 / 13 / 1,412 total. Raw disposition suffix counts do not select this revalidation queue.
- The isolated runner used OTP 29.0.3 below project pin 29.1.1. The full BE/FE release gate, complete signed-wire matrix, cross-node HA verification, changelog synchronization, and social-b then social-a rollout remain pending. This comparison made no BE product-source or live-node change.


## Native API/UI Forgejo ECDSA JWK and DPoP key-shape comparison - 2026-10-23

- Re-reviewed Forgejo 8921358345d7ee42daf4fb478adfd4c782402a6f against the official diff SHA256 46669d9c42deca49b13b6148ee984fa4908244cc07b3fe1ced0b283a629c4d9f. It changes ECDSA JWK serialization to fixed-width coordinates, checks exact coordinate encoding lengths, and validates the uncompressed point.
- Native actor-key verification accepts Ed25519 public JWKs and RSA PEMs, not public ECDSA JWKs. The relevant native counterpart is ATProto ES256/P-256 DPoP stored-key validation: canonical full-width coordinates/scalar, scalar bounds, derived-point consistency, signing-purpose validation, and public-only proof JWK projection. The focused DPoP contract/proof run passed 51 tests and formatting passed. Source receipt SHA256=79277853f836e33bca92c765523468787f6a447f7a53c4cb4f03203ca191f373; review docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BE.md SHA256=3043b56ea443d3b160bccab374c8329c81354cde8da63ce27b1f9848f8caa137.
- Updated the exact candidate row to native_dpop_p256_jwk_key_shape_current_source_scoped_qualified_release_pending. The tracked Native API/UI revalidation tally advances from 1,399 dispositioned / 13 open-revalidation to 1,400 / 12 / 1,412 total. Raw disposition suffix counts do not select this revalidation queue.
- The focused runner used OTP 29.0.3 below project pin 29.1.1; existing compiler warnings and missing optional timezone data are recorded. The latest full BE suite remains non-green with 19 failures, and FE strict dependency/browser qualification remains open. Global release qualification, changelog synchronization, cross-node HA and social-b then social-a rollout remain pending.


## Native API/UI Forgejo JWT key-family qualification - 2026-10-23

- Re-reviewed Forgejo 6da0518d095d2f75cbada58bca11ac8d88a0a1d1 against official diff SHA256 b919dad877271d8e899b8d4c104825193c2eabad3d00cdcdbbdd8430aae28783. The peer adds key-family-specific signing and verification configuration validation.
- Native Pleroma.JWT validates mail-link signer compatibility at both Joken hooks, rejects recognized asymmetric key documents used as HMAC secrets, preserves legitimate binary secrets and supported RSA/PSS/EC/EdDSA algorithms, and keeps ATProto DPoP ES256 independent. Current-source JWT suites passed 33 tests and formatter validation passed. Receipt SHA256=06de03ea72946af897565406dadbba5d14bb77c386716f71f2ed762da45415ef; review docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BF.md SHA256=cbd09729399e772eabe2a15c8aa7535d400cd065b8e4e6ad847c3017fff4dd14.
- Updated the exact row to native_jwt_key_family_current_source_scoped_qualified_release_pending. The tracked Native API/UI revalidation tally advances from 1,400 dispositioned / 12 open-revalidation to 1,401 / 11 / 1,412 total. Raw disposition suffix counts do not select this queue.
- The isolated runner used OTP 29.0.3 below project pin 29.1.1; existing compiler warnings and absent optional timezone data are recorded. Full BE remains non-green with 19 failures, and FE strict dependency/browser qualification remains open. Global release qualification, changelog synchronization, cross-node HA and social-b then social-a rollout remain pending. No product source, changelog, build artifact or live node changed.

## Native API/UI WordPress ActivityPub consent authority qualification - 2026-10-23

- Re-reviewed WordPress ActivityPub `d5c4a21982450e6c072dc454321128f72d1a442f` against its complete official diff SHA256 `b4fef3b3853018fd1b9d14a0e7f2f9cf5c2bcbe6683ee14e4722e9fb16920569`. Native consent does not render a client website link; client names are escaped and loopback callback matching compares raw non-port URI components. The current BE source routes false `force_login` through current-token and client checks, with same-client, cross-client, out-of-band, and revoked-token controls.
- Current-source scoped qualification passed 11/11 consent tests, and formatting passed for the controller, consent test, and shared group-cursor test. The run used an explicit `/qa/source` mount and the in-container source manifest check passed. The live BE worktree's untracked shared group-cursor test and the r4 snapshot match at SHA256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`; that shared file was not edited. Receipt `r4-consent-client-authority-qualification-receipt.json` SHA256 `a82e74e01ed17af3f63f98eff2d91baf80c1363b542d6b32d1c4b5f0c30d82c5`; review `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_WORDPRESS_ACTIVITYPUB_OAUTH_CONSENT.md` SHA256 `6987090d843971e128fa68501dd72b8322a9a52ab7c203f5037d414810fb17c6`.
- Updated the exact row to `native_oauth_consent_client_authority_current_source_scoped_qualified_release_pending`. The tracked Native API/UI tally advances from 1,401 dispositioned / 11 open-revalidation to 1,402 / 10 / 1,412 total. Raw disposition suffix counts do not select this queue.
- The isolated runner used OTP 29.0.3 below project pin 29.1.1. The accepted Mix run reported 11 passed followed by its empty exit-time ExUnit run; a separate run with `UNFATHOMABLY_QUALIFICATION_REPORT=1` rejected the path and is excluded. Full BE remains non-green with 19 failures and 107 excluded, and FE strict dependency/browser qualification remains open. Global release qualification, changelog synchronization, cross-node HA, and social-b then social-a rollout remain pending. No product source, changelog, build artifact, or live node changed during this scoped qualification.

## Native API/UI WordPress ActivityPub C2S authority current-source qualification - 2026-10-23

- Revalidated WordPress ActivityPub 24b06ea28bbee89a460b7d52664b381d718997ff against official diff SHA256 b5f73657b00a1251175f67e89d9714e5b8ee1be2a1574724fcd37bb14f6ca304. The exact row is in native-api-ui-272 and the current native pass queue.
- The local equivalent uses authenticated C2S account authority and the actual persisted object or collection. Current contracts cover Add/Remove collection ownership, local group roles, denied-write rollback, Delete, Update and Undo against the original saved activity actor. No WordPress site/blog actor port is claimed.
- Current-source qualification passed 30 local root/C2S tests and 32 Update authority tests (62 total); formatter passed. The full 3,598-file capture manifest passed before and after. Shared group-cursor test SHA256 is 32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d. Receipt SHA256 is DF3E094D733628E42B6121CB2991B3712DC20A2338BB4676CBF559B077A8F012; review SHA256 is 0F039AF9B09EFB47067904C50A7175F410BAE71BB62969E7759FAF5B793CAD63.
- Direct Mix and formatter exits were 0. The outer runner reported 2 because its footer comment followed the shell exit command. OTP 29.0.3 is below the project pin 29.1.1. Existing ReceiverWorker warnings and missing optional timezone data are recorded. The earlier clean-tree attempt failed while compiling fast_html through the read-only dependency mount and did not reach ExUnit; it is excluded.
- Updated the exact row to native_c2s_object_collection_and_undo_authority_current_source_scoped_qualified_release_pending. The maintained Native API/UI tally advances from 1,402 dispositioned / 10 open-revalidation to 1,403 / 9 / 1,412 total. Raw disposition suffix counts do not select this queue.
- Consolidated BE/FE release qualification, changelog synchronization, and social-b then social-a deployment remain pending. This pass changed no product source, FE file, changelog, or live node.


## Native API/UI Discourse root-post authorization current-source qualification - 2026-10-23

- Re-reviewed Discourse da06ac82b6d2d2ab9449835c58cee532216e279b against the official primary diff SHA256 f6d4b05cc3193261da4928a80ebe0e366d9abce4ef3d3d236a072bf71d77e285. The upstream endpoint authorizes the topic's first post before saving topic-level last-checked fields; its regression denies a reply author without changing those fields.
- Native Pleroma has no identical automation route or last-checked field. Its directly related persisted-root authority boundary is implemented for local ActivityPub Lock operations. The current contract explicitly denies reply ownership as authority over a parent root while preserving root-owner and permitted group-moderator operations.
- Canonical side_effects.ex and local_root_authority_contract_test.exs still match the captured SHA256 values recorded in UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_DISCOURSE_ROOT_AUTHORITY.md. The captured root/C2S suite passed 30 cases, the related Update authority suite passed 32, formatter passed, and the 3,598-file source manifest passed before and after. Runner OTP 29.0.3 is below pinned 29.1.1; receipt SHA256 is df3e094d733628e42b6121cb2991b3712dc20a2338bb4676cbf559b077a8f012.
- Updated the exact ledger row to native_root_object_authorization_current_source_scoped_qualified_release_pending. The maintained Native API/UI tally advances from 1,403 dispositioned / 9 open-revalidation to 1,404 dispositioned / 8 / 1,412 total. Review SHA256 is 53f674479df90999aea20d6bc5d72faac3a1e53368ef2bcb202b44549d5b4f1a; raw disposition suffix counts do not select this queue.
- Consolidated BE/FE release qualification, changelog synchronization, and social-b then social-a deployment remain pending. This revalidation changed no product source, FE file, changelog, build artifact, or live node.

## Native API/UI Pixelfed boost content-warning current-source revalidation - 2026-10-23

- Revalidated Pixelfed ed699ff35974e1619f0479a76ea6d53dfd38638e. Canonical StatusView now carries the original sensitive and spoiler_text fields on both the flattened boost envelope and nested status.
- Current-source BE test passed 1/1 selected cases with 56 excluded, exit 0, in a 3,603-file capture. Source manifest SHA256 ddfdbb6ea2f041f93f74a8d660d25866ed60932340cfe070bf50bd8d091617e5. The private database stopped and the repository guard passed.
- Existing FE nested-original unwrapping and warning-overlay tests passed 25/25. A new mounted flattened-envelope test with reblog set to null passed 1/1, showing the outer spoiler text and keeping media hidden. Total scoped FE cases: 26. They ran on Node 24.16.0 below the declared 26.12.1 minimum, so full FE qualification remains open. The shared group cursor scope test was included unchanged at SHA256 32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d.
- Updated the current ledger row to native_boost_content_warning_policy_current_source_scoped_qualified_release_pending. The historical 1,412-row owner crosswalk marks this SHA native_boost_warning_workflows_qualified_closed; this is a current-source revalidation of an owner already closed in the original 206-open view. The maintained count remains 1,404 dispositioned / 8 open-revalidation / 1,412 total.
- BE and FE full release qualification, browser validation, artifact assembly, and HA deployment remain pending. Updated receipt SHA256 335cab77c7ed479987c882e138ebbccbf5c0b32e69960a95bcb3745284db521a; review SHA256 a9823473c2efd3b98d2795c793c907b8a932d655f274c1e32730f202701cc6d6.

## Native API/UI Sharkey input/select current-source revalidation - 2026-10-23

- Rechecked `TransFem-org/Sharkey@2f1b726a80e0db8b5aa6273afb69c578882c1481` against the current input/select owner. The prior pinned-runtime receipt passed 24/24 focused tests; all five source/test hashes still match.
- Updated the exact row to `native_clock_input_select_geometry_current_source_scoped_qualified_release_pending`. The maintained tally advances from 1,404 dispositioned / 8 open-revalidation to 1,405 / 7 / 1,412 total. Review `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_SHARKEY_INPUT_SELECT.md` SHA256 `D771BA5D18CEB6F67C23D88D6E9F8B921BC41241A4FA79008A3B767060F0DF14`; focused receipt SHA256 `6F6C7AC07CA95DB618A204D03E2EDC4CE1D6B4A7E96CB21021BE666732E432E8`.
- This does not clear the six failures in the older broader FE receipt or the live missing input bundle. Full FE release qualification, immutable artifact delivery, served-bundle/browser checks, and social-b then social-a deployment remain pending. No product source, generated artifact, or live node changed.

## Native API/UI Fedify portable signed-child no-port disposition - 2026-10-23

- Reconciled `fedify-dev/fedify@775bbc35035722d1233552f716584087901641fc` against the existing patch proof and the current BE/FE source owners. Its signed-child context rule applies to portable gateway sends; the application has no FEP-ef61 portable send or gateway route. The only matching source mentions are comments documenting that boundary.
- Updated the exact row to `native_portable_signed_child_send_no_local_gateway_owner_no_port_closed`. The maintained tally advances from 1,405 dispositioned / 7 open-revalidation to 1,406 / 6 / 1,412 total. Review `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_FEDIFY_PORTABLE_CHILD.md` SHA256 `A0372E2AE1A971E746F8F4C9C8FCBC2733A44FE40482B2FE07337EC66E1D0DCA`; exact source-owner evidence and the no-port limit are recorded there.
- This is a no-port disposition for this transport path, not a claim of portable-gateway support. No source, tests, build artifact, changelog, or live node changed.

## Native API/UI Mastodon FormatJS ICU parser - 2026-10-23

- Re-reviewed `mastodon/mastodon@8cf326a4233a819fb48949e899bd210acfc3ef92` against primary diff SHA256 `0f4fa536caff9e8c41c1f34699d0801752485783abe98fa19b3ffba33f499bdd`. The direct `@formatjs/unplugin` package is absent, but the shared ICU parser owner overlaps. Canonical FE now resolves runtime and transform-tooling parents to parser 3.5.21, and immutable Yarn install passed under Node 26.12.1. Receipt: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_FORMATJS_PARSER.md`.
- Updated the exact ledger row to `native_formatjs_icu_parser_resolution_3_5_21_implemented_release_pending`. The current Native API/UI tally advances from 1,406 dispositioned / 6 open-revalidation to 1,407 / 5 / 1,412 total. Exact SHA membership was checked against the open historical crosswalk; the row had no prior audit disposition.
- FE tests, production build, browser checks, and live rollout remain pending. No live node changed in this batch.

## Shared BE QA capture check - 2026-10-23

- The shared-owner `test/pleroma/web/mastodon_api/controllers/group_cursor_scope_test.exs` was included at SHA256 `32272920AA48F98169279C136F18CD2710F54B4862304B0E5F1BD1158A378D8D` in the refreshed BE source manifest and pinned by the full-capture staging guard. The latest 3,603-file scoped capture also contains that exact hash.
- The broader BE suite remains non-green at 12,604 / 12,623 passed, 19 failures, and 107 excluded under OTP 29.0.3 against the pinned 29.1.1. This file inclusion does not clear those release blockers.

## Native API/UI current owner-selector reconciliation - 2026-10-23

- Recomputed the current API/UI cohort from the exact repository/SHA owner view. The retained open-43 selector snapshot is `E:\codex-state\unfathomably-native-api-ui-current-open43-20261023\open-revalidation-43.csv` (SHA256 `BE4038FAAAE323C27B4C5B8982E8B699FE11E1844FCABBA5134190EBD251BED7`) and its receipt is `selector-receipt.json` (SHA256 `7F113F733B436FED986A899F8C32CB2F5F2623D31352D3063EDECBC4657DC853`).
- All 43 snapshot rows join uniquely to the current 1,412-row ledger. Since that receipt, 36 row dispositions changed; 35 left the selected open cohort and one changed disposition remains open. Reapplying the receipt's owner selector yields 8 current open rows. Current ledger SHA256: `57D3B7B2C5FDF9F92C1CB20B6CE00AB666B98B2C6B0E477C9AD82ACB75658B63`.
- This exact membership supersedes the later 1,407 dispositioned / 5 open tally, which does not match the current selector. Reconciled API/UI view: 1,404 dispositioned / 8 open-revalidation / 1,412 total. Relative to the original 206 open/revalidation cohort, 198 are now dispositioned and 8 remain open. Raw disposition suffix counts alone are not the selector.
- The Mastodon ESLint shared-owner row `mastodon/mastodon@cac892c707ce0fdae3242d4b0bdbe3fdd6a92e1d` retains its current `reviewed_peer_local_lint_only` disposition. Its supplemental FE checks are recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_MASTODON_ESLINT.md`; this reconciliation does not replace the parallel owner's disposition. Full FE tests, production build, browser checks, and complete release qualification remain pending.

Exact remaining owner rows:

- `fedify-dev/fedify@e12efd6328281ae40169d25cc63bfa0a41cdd10c`
- `mastodon/mastodon@0af05603bbdef4ed2f50ac1da3bf05bd007c8b7a`
- `pixelfed/pixelfed@227174bd626b2d9a766ca03d3b82b539305dfd76`
- `pixelfed/pixelfed@a4b4fb3a583c4de5f603fa03092d580336d208c3`
- `pixelfed/pixelfed@c32642e686d1f6765bccb650d687d1c2b8a6a5c4`
- `pixelfed/pixelfed@ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f`
- `rimu/pyfedi@4eea6189080caae82a4f5296cd490edbab8c823f`
- `TryGhost/ActivityPub@40c2cfb5d43f53608b7a8678cf86d368acb6651a`

## Native API/UI Mastodon lockfile current-source qualification - 2026-10-23

- Revalidated `mastodon/mastodon@0af05603bbdef4ed2f50ac1da3bf05bd007c8b7a` against primary lockfile diff SHA256 `A2882AA2DFAF567747CC94BDCEC2D6BD1B71B0574731F3A3A201E0A262DDCA0B`. Canonical FE now resolves the eight remaining compatible transitive packages recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_MASTODON_LOCKFILE.md`; its SHA256 is `E12B6B83346009724074B793D7D759F4E618C9B17F66E86632C2699273FEC232`.
- Yarn 4.18.1 immutable install passed with the lock unchanged. Scoped FE qualification passed 70/70 federation/source tests and 9/9 focused DOM/lifecycle tests. Vite 8.3.2 built 1,982 files (47,034,915 bytes) into an isolated output directory. The receipt SHA256 is `17DA1062D949369EAB783039FA0F42B66AA74C93DA21F2D355F04B76F4B5AC8E`.
- The broad FE `test:run` was non-green; its PowerShell wrapper did not retain final totals. It showed one failing case each in the Worlds state workflow and model-viewer lifecycle files. Both files passed in the focused two-worker rerun. The broad suite is not counted as passed and must be rerun as part of final FE qualification.
- Updated the exact ledger row to `native_mastodon_shared_dom_lockfile_current_source_scoped_qualified_release_pending`. The current Native API/UI selector advances from 1,404 dispositioned / 8 open-revalidation to 1,405 / 7 / 1,412 total. Relative to the original 206 open/revalidation cohort, 199 are now dispositioned and 7 remain open. Current ledger SHA256: `B7BD52B89C3A1E47E7AFDDE5D675AB21BACC5318413169091DC66D83FA08F985`.
- Full FE strict and browser qualification, dependency audit, remaining BE release qualification, changelog synchronization, and social-b then social-a deployment remain pending.

## Native API/UI Pyfedi JPEG XL scoped qualification - 2026-10-24

- Qualified ledger row 632, `rimu/pyfedi@4eea6189080caae82a4f5296cd490edbab8c823f`, against the existing MIME/decoder/preview review. The exact row now has disposition `native_jpegxl_remote_preview_current_source_scoped_qualified_release_pending`; review: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_PYFEDI_JPEGXL.md`.
- Focused BE qualification passed 5/5, including valid byte sniffing, both MIME preview paths, malformed-input signed-proxy fallback, and RSS enclosure import. FFmpeg 6.1.1-3ubuntu5 exposed `libjxl`. The isolated receipt is `/var/tmp/unfathomably-be-native-api-ui-filtered-qa-20261024T034103Z/results/jpegxl-preview-focused-20261024T044218Z`; test-log SHA256 `91f0c28dd01d01b5f49ff29a0d8f593dec20f6c4f675d9b2984546be33e25733`.
- The capture pinned the current shared group-cursor test at SHA256 `32272920AA48F98169279C136F18CD2710F54B4862304B0E5F1BD1158A378D8D` and excluded only the five concurrent search-index files. Private test DB removal, PostgreSQL stop, test-secret restoration, and post-run source parity all verified.
- Current ledger SHA256: `8CB1316F1FC549D3C7453C99F71F6ABE771450064A3E7383BAEAE0E869FB9EA3`. This is a row-level disposition; the aggregate owner-selector tally still needs reconciliation against the current selector before a new total is recorded.
- Full BE/FE release qualification and live deployment remain pending. No social-a or social-b node changed.

## Final five legacy candidate dispositions - 2026-10-24

- Continued from the maintained 1,407 dispositioned / 5 open checkpoint. Updated only rows 555, 556, 557 (Mobilizon) and 653, 773 (Pixelfed), with exact rationale in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_REMAINING_FIVE.md`.
- Mobilizon rows 555, 556 and 557 are closed as no-port decisions: the actor fixture is already handled and the local timezone backend requires the current SpatialIndex dependency; the fixed retry policy does not match the bounded native media path; applicable dependency versions are already equal to or newer than the peer lock update.
- Pixelfed row 653 is deferred to the separate private block-sync owner; this does not claim private block synchronization is implemented or qualified. Row 773 is deferred because the 305-file Laravel merge has not been fully decomposed into individual native behavior contracts.
- Current maintained tally: 1,412 dispositioned / 0 open / 1,412 total. Two dispositions are explicit deferrals. Current ledger SHA256: `209F850676E2A5650CF340FDCEFCCD76DC5AF3699E49FF6D4B47E56454BEF1B7`.
- No product source or changelog changed in this disposition pass. The full BE suite and FE release qualification remain incomplete; no social-a or social-b node changed.

## Correction: Native API/UI owner-selector tally - 2026-10-24

- This correction supersedes the preceding `Final five legacy candidate dispositions` section and its 1,412 / 0 claim. That pass used the historical 1,407 / 5 chat checkpoint. The user selected the current audit owner-selector checkpoint of 1,405 dispositioned / 7 open after Mastodon lockfile qualification. Membership follows the exact owner selector, not raw disposition suffixes.
- Restored only five mistaken disposition edits to their prior open states: Mobilizon `1bf5107a027066fddb4117c60fd5850c643ae2fb`, `b00757c22341e829270de39673cc4df52e7b1c20`, `121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a`; Pixelfed `ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f`, `a4b4fb3a583c4de5f603fa03092d580336d208c3`. Preserved the concurrent PyFedi pass-18 disposition and evidence for `6e01dbb25fb45d69e861ddd6d8f500acbf50d07f`. Current ledger SHA256: `4AE0493B7D27CE04321BF2DF2E32EC04B09105A550EB945D91271040C99029A1`.
- The seven remaining owner-selector rows are Fedify `e12efd6328281ae40169d25cc63bfa0a41cdd10c`; Pixelfed `227174bd626b2d9a766ca03d3b82b539305dfd76`, `a4b4fb3a583c4de5f603fa03092d580336d208c3`, `c32642e686d1f6765bccb650d687d1c2b8a6a5c4`, `ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f`; PyFedi `4eea6189080caae82a4f5296cd490edbab8c823f`; Ghost ActivityPub `40c2cfb5d43f53608b7a8678cf86d368acb6651a`.
- Removed the incorrect standalone `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_REMAINING_FIVE.md`. No product source, changelog, build, or live node changed during this correction. Full BE/FE release qualification and social-b then social-a rollout remain pending.

## Native API/UI Pixelfed staging merge reconciliation - 2026-10-24

- Reused the complete Pixelfed #7451 source review at docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_PIXELFED_MERGE_7451.md (updated SHA256 B86E4BCA60CE7AB85A1A1DD40D0CEFF6C8DEDFEA860912C9420F38E9F31A39E9) and its pinned 965,141-byte primary diff (SHA256 1476c2de7a74e835c9cc047d3841ee7798a05c39c209935eeb85ad7e79265f61). The review covers the runtime areas left unresolved in the earlier note and finds no compatible native port.
- Reconciled only native-api-ui-013 and its exact Pixelfed row. The row now records foreign_pixelfed_305_file_merge_reviewed_native_owners_no_direct_port_closed. The referenced native owner test files exist, but no candidate-specific test run is claimed because this is a no-port review and no product source changed.
- The maintained selector advances from 1,405 dispositioned / 7 open to 1,406 dispositioned / 6 open / 1,412 total. Remaining owner-selector rows: Fedify e12efd6328281ae40169d25cc63bfa0a41cdd10c; Pixelfed 227174bd626b2d9a766ca03d3b82b539305dfd76, c32642e686d1f6765bccb650d687d1c2b8a6a5c4, ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f; PyFedi 4eea6189080caae82a4f5296cd490edbab8c823f; Ghost ActivityPub 40c2cfb5d43f53608b7a8678cf86d368acb6651a.
- Ledger SHA256 after reconciliation: 2074200E237B00AF744216A0E91270F5BC3F795AAED95CF27BBBAD39D6E8AA43. No product source, FE/BE changelog, build, test, or live node changed in this disposition.

## Native API/UI Ghost ActivityPub lockfile owner and security reconciliation - 2026-10-24

- Revalidated TryGhost/ActivityPub 40c2cfb5d43f53608b7a8678cf86d368acb6651a against parent 83f7b3715cf0ac80904b48599e8950d1404380b1. The upstream patch changes pnpm-lock.yaml only. Two independent official .diff downloads match SHA256 60f80c21d96df6ea171ab441382d9fb6ef0793f6a0dfb261eeba22675e0a0751; raw parent/head lockfiles match the abbreviated Git blob IDs in the diff.
- The exact pnpm package/snapshot comparison finds 65 changed names; 39 overlap with the current FE Yarn graph and 26 are absent. FE owner checks retain the current Vite 8.3.4 and Undici 6.29.1/8.12.2 fixes; @noble/hashes 2.0.1 fits its owner range; es-module-lexer stays 2.3.2 under Vitest 5.0.3's ^2.3.2 requirement. @grpc/grpc-js and Google Cloud packages are absent from the FE graph.
- Reused and qualified the existing FE HTML owner work: 16/16 tests passed under Node 26.12.1/Yarn 4.18.1. The three existing Three/model-viewer test files passed 24/24, with exit 0.
- Updated only the exact Ghost ledger row to foreign_ghost_lockfile_fe_owner_security_scoped_qualified_no_direct_be_port_closed. The owner selector advances from 1,406 dispositioned / 6 open to 1,407 / 5 / 1,412 total. The five remaining rows are Fedify e12efd6328281ae40169d25cc63bfa0a41cdd10c; Pixelfed 227174bd626b2d9a766ca03d3b82b539305dfd76, c32642e686d1f6765bccb650d687d1c2b8a6a5c4, ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f; and PyFedi 4eea6189080caae82a4f5296cd490edbab8c823f.
- Ledger SHA256 after this reconciliation: 004644A625DEFFA1EF6F0D6F8EF8A2938A9AE9F8EA1D17E6FE1F573B0C723E28. Ghost review receipt SHA256: FD0787789A1CEBCAAAF0DCD404FA49A29E2B4AE5C7FB7E0A02C5B530F8D0E57E.
- No product source, FE/BE changelog, build, browser session, or live node changed during this disposition. Full FE production build/browser qualification, remaining BE release qualification, and social-b then social-a deployment remain pending.

## Exact current 206-cohort and Native API/UI reconciliation - 2026-10-24

- Reapplied the retained Native API/UI owner selector to the current ledger, without repeating its completed reviews. The user-selected 1,405 / 7 checkpoint was the working baseline; the Pixelfed #7451 row and Ghost lockfile row have since been closed, producing the current global ledger tally of 1,407 dispositioned / 5 open / 1,412 total. This leaves 201 of the original 206 candidates dispositioned and 5 open. Current ledger SHA256: 004644A625DEFFA1EF6F0D6F8EF8A2938A9AE9F8EA1D17E6FE1F573B0C723E28.
- The five current open rows across the 206-item cohort are Gancio 28181f0c8198848262158e405a87d9ff37de2fa7; Mobilizon 1bf5107a027066fddb4117c60fd5850c643ae2fb, b00757c22341e829270de39673cc4df52e7b1c20, and 121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a; and Pixelfed ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f.
- Reapplying the exact owner-marker predicate from E:\codex-state\unfathomably-native-api-ui-current-open43-20261023\selector-receipt.json (receipt SHA256 7F113F733B436FED986A899F8C32CB2F5F2623D31352D3063EDECBC4657DC853) to the current ledger leaves one open Native API/UI row: Pixelfed private BlockSync ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f. The other four global opens are outside that owner-marked slice.
- The prior seven-row tail after the 1,405 / 7 checkpoint is historical, not a queue to replay. Fedify e12efd6328281ae40169d25cc63bfa0a41cdd10c, Pixelfed 227174bd626b2d9a766ca03d3b82b539305dfd76 and c32642e686d1f6765bccb650d687d1c2b8a6a5c4 already have closed dispositions in the ledger and the current-head followup receipt; PyFedi 4eea6189080caae82a4f5296cd490edbab8c823f is scoped-qualified with release qualification pending. Reused the existing Pixelfed #7451 review for a4b4fb3a583c4de5f603fa03092d580336d208c3; the Ghost receipt is UPSTREAM_MATRIX_LEGACY_ROW1344_GHOST_2026-10-24.md (SHA256 FD0787789A1CEBCAAAF0DCD404FA49A29E2B4AE5C7FB7E0A02C5B530F8D0E57E).
- The parallel BE task has a separate ML-DSA forwarding-verifier source/test/changelog change. Its focused test stopped before ExUnit because the Windows majic build requires arpa/inet.h; it remains unqualified and undeployed. This batch changed no product source, product changelog, FE artifact, or live node.

## Mobilizon dependency owner reconciliation - 2026-10-24

- Reused the current canonical package owner graph and Hex advisory records to close kaihuri/mobilizon 121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a. The current BE lock resolves h2 0.12.4, hpax 1.1.0, mint 1.11.0, phoenix_template 1.1.0, quic 2.1.1, tz_world 2.5.0, and webtransport 0.4.8, all equal to or newer than the peer targets. Hackney is absent from mix.lock. FE uses Sentry browser/React, not Sentry Vue. The new receipt records the exact package/advisory mapping.
- This advances the global open ledger tally from 1,407 / 5 to 1,408 / 4 / 1,412 total, or 202 dispositioned / 4 open in the original 206-candidate cohort. Current ledger SHA256: EE168356F5D2BA51748C6754384BDFF75586867C9293B2A5DB96459F3361CCE8. Receipt SHA256: 2F2B16E7A7F659B1AEE68BCBC5EFC23260ED0DA8623AB7AEFEF84697E053E9E3.
- The four current global open rows are Gancio 28181f0c8198848262158e405a87d9ff37de2fa7; Mobilizon 1bf5107a027066fddb4117c60fd5850c643ae2fb and b00757c22341e829270de39673cc4df52e7b1c20; and Pixelfed ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f. The Native API/UI owner-marked open row remains Pixelfed ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f; the other three are outside that owner slice.
- This dependency-only disposition changed no BE/FE source, dependency lock, product changelog, test, build, or live node. Full release qualification and the social-b then social-a rollout remain pending.

## Final Native API/UI disposition reconciliation - 2026-10-25

- The user-selected 1,405 dispositioned / 7 open checkpoint remains historical. The last appended audit checkpoint listed 1,408 / 4 overall (202 / 4 in the original cohort) and named Gancio, two Mobilizon rows, and Pixelfed. Its Gancio entry is stale: the current ledger already records `native_bounded_integrity_proof_safe_noport_closed`, supported by the existing row-288 receipt.

- Finalized the three other current open rows: Mobilizon `1bf5107a027066fddb4117c60fd5850c643ae2fb` as `tz_world_update_backend_alignment_fixed_qualified_closed`; Mobilizon `b00757c22341e829270de39673cc4df52e7b1c20` as `no_port_remote_media_proxy_architecture_closed`; and Pixelfed `ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f` as `native_block_sync_private_review_deferred_default_off_closed`. The BlockSync result is an explicit default-off deferral, not feature or release qualification.

- Current reconciled tally: 1,412 dispositioned / 0 open in the full ledger; 206 / 0 for the original cohort. No prior rows from the selected 1,405 / 7 checkpoint were re-reviewed.

- Ledger SHA256: `dea759d0dd3280f5b6a2681aa21381caf8e57eaa248e63db5284bd60aa23ab74`. Review: `UPSTREAM_MATRIX_FINAL_DISPOSITIONS_2026-10-25.md`, SHA256 `d552aee8b32bf012c1a78d9fd35f86d0792fc77406664ec880ec19e0186770d6`. Gancio receipt SHA256: `6a9d0d1afa8cf40bea7f4142a16d3901a50e27a40618817c7d877ef26f5b98ed`.

- This ledger reconciliation changed no product source, build artifact, production database, or live application file. Full BE/FE qualification and the social-b then social-a rollout remain separate gates.

<!-- end of final Native API/UI disposition reconciliation -->
