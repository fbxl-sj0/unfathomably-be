# Upstream matrix progress addendum: 2026-10-20

This addendum preserves the last defensible counts without merging overlapping
receipts or unrelated commit corpora.

## Remaining work, by corpus

- Federation execution matrix: 52 lanes total, comprising 51 source-backed
  repositories and one hosted behavior-only FediGroups lane.
- Last fully reconciled source-lane snapshot: 4 of 51 lanes had patch-level
  review; 47 still needed patch-level review. Within those 47, three had only
  subject screening, one was rate-limited, and 43 had not been reached.
- Since that snapshot, additional Pixelfed, Fedify, PeerTube, and BookWyrm
  receipts overlap. They have not been deduplicated into a replacement
  numerator; 4/51 is a baseline, not a current completion claim.
- BookWyrm: five selected patches from October 13-20 were examined; VIAF
  interoperability is implemented, while four other reviewed changes were
  rejected as non-equivalent or not ported. The lane remains open.
- Separate September 22-30 commit window: 1,412 commits across 33 projects;
  exact open-row disposition count is still uncomputed. Do not add it to the
  51-lane matrix count.
- Separate Mastodon review: 119 commits screened, six patch-reviewed, 113
  still needing patch-level dispositions.
- The 2025 historical commit corpus still lacks a reconciled denominator and
  cursor. Do not report a percentage or combine it with the other corpora.

## Next actions

1. Deduplicate receipts by repository and full commit SHA, then update the
   51-lane numerator from evidence, not receipt-file count.
2. Continue patch-level review on unreviewed source-backed lanes.
3. Compute open-row dispositions for the 1,412-commit September corpus and
   reconcile the 2025 corpus denominator.
## Count and qualification correction

- The five selected BookWyrm patches comprise two VIAF-related changes applied and three changes not ported. Any earlier wording in this addendum saying four other changes were rejected is incorrect; this correction is authoritative.
- FE focused test: runner started but returned no assertion output and was stopped. BE test: not run due to the known uname dependency-build blocker. No deployment.

## Superseding accounting correction - 2026-10-20

- Owncast is closed for this audit at v0.3.0. Do not spend more review time
  rechecking that lane unless new upstream commits appear.
- The source-backed denominator is 51 repositories; the execution matrix is
  52 lanes including the hosted behavior-only FediGroups target. Prior wording
  that treated all 52 as mapped source repositories is superseded.
- The 4/51 reviewed and 47 remaining count is a historical 04:53 UTC snapshot,
  not the current state. Later receipts overlap. Until exact SHAs are
  deduplicated, current unique source-head progress and remainder are unknown.
- The 1,412-row window is the September 22-30 source-commit corpus across 33
  project/repository/branch combinations. It is not the API/UI backlog, and
  its per-row disposition total has not been computed.
- The separate Mastodon October 12-20 corpus is 119 commit subjects, with six
  patch-reviewed and 113 still needing patch-level dispositions.
- The 2025 corpus and the reported 1,412-item API/UI backlog remain
  unquantified/unverified; neither is added to the above totals.
- The 83 review receipts and 258 SHA references are evidence pointers, not a
  full-review numerator.

### Current continuation disposition

NIP-01 commit `37db639582d8` clarifies that explicit empty filter arrays match
no events. The local `Pleroma.Nostr.Protocol` already enforces that behavior,
and its existing protocol test covers empty `ids`, `authors`, `kinds`, and tag
arrays as well as the absent-selector case. This is covered behavior, not a
new implementation; no test run or deployment is claimed.

## PeerTube current-head window - 2026-10-20

- The official develop-branch API returns 32 commits by committer timestamp from October 13 onward. Thirteen are translation-only and 19 are other code, UI, operational, documentation, or dependency changes.
- Four commits have patch-level comparisons: RTMP session cleanup, playlist-backed video markup, local-video comment-feed filtering, and LDAP two-factor authentication. No direct product port was selected; the LDAP path has an open comparison for per-user password-check throttling.
- Fifteen of the 19 non-translation commits remain at subject-only or partial review. The channel-sync retry-order patch detail was unavailable and remains open.
- Receipt: docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_PEERTUBE.md. This source-backed lane remains incomplete.

## Correction: channel-sync commit detail and current review count

The prior statement that commit details for 327f6697305026cd7afacb3e50075f2074fa46f8 were unavailable was incorrect. My request omitted the f after 327; the corrected official API request succeeded. Do not treat the earlier 422/404 as an upstream access problem.

The commit carries a fromChannelImport marker across retries and retains the source video publication timestamp when a delayed import is published. Its regression test fails the first item in an external channel import, retries it, and asserts that the final channel order still matches the upstream order. This is a patch-level source review; comparison against local inbound ActivityPub and remote-source retry semantics remains pending.

Commit 4b6777c83d8e147c5474e7fce4fe19b1d1fe29c8 was also inspected. It makes PeerTube video redundancy timeout configurable and uses that distinct timeout for active mirror downloads and orphan cleanup, rather than reusing the video-import timeout. The local media-replica cleanup/transfer boundary remains to be compared.

Updated PeerTube accounting: 32 commits in the committer-time window, 13 translation-only, 19 other changes, six non-translation patch diffs inspected, and 13 still subject-only or partial. No product patch is selected yet.

## Current quantified status (2026-10-20 continuation)

- Compatibility matrix: 52 behavior lanes total, comprising 51 repository-backed projects and one behavior-only FediGroups lane.
- Recent-commit corpus: 1,412 commit rows across 33 project/branch streams. The aggregate row-state numerator has not yet been reconciled, so an exact global remaining-row count is not supportable yet.
- The previously cited 4/51 completed and 47 remaining was a 04:53 UTC snapshot. It is historical, not a current count; do not repeat it as current progress.
- PeerTube seven-day slice: 32 commits total; 13 translation-only; 19 substantive. 16/19 substantive changes have complete dispositions, with 3 partial reviews queued (`172d446`, `341818e`, `e911c75`). No direct port is justified so far.
- Separate 2025 Mastodon subject screen: 119 subjects, 6 patch-reviewed, 113 remaining. This is not counted in the 1,412-row recent corpus.
- Separate API/UI inventory: 1,412 items and 206 previously labeled open; those labels remain unverified and are not combined with commit counts.
- Remaining work: finish the three PeerTube partial reviews; reconcile row-level states across all 33 streams; audit the remaining repository-backed lanes; separately reconcile the 2025 Mastodon cursor and the API/UI backlog.
- Next action: complete those three partial PeerTube reviews, then move to the next matrix repository. Do not revisit Owncast unless its source has new commits.
## Additional quantified delta, 2026-10-20

- PeerTube seven-day lane: 19/19 substantive commits now dispositioned; 13 translation-only commits screened and excluded from patch review.
- Mastodon seven-day lane: 103 commits total; 6 patch-reviewed; 97 remain patch-unreviewed.
- The two lanes account for 25 substantive patch dispositions in this continuation. This is a verified delta only, not the cumulative 1,412-row corpus numerator.
- Global recent-commit remainder is still unresolved until all 33 stream ledgers are reconciled. Do not turn the 25-commit delta into a global percentage or revive the stale 47/51 repository count.
## Mastodon moderation-sync candidate update, 2026-10-20

- Mastodon seven-day window: 103 commits. State: 6 patch-reviewed with dispositions, 1 large domain moderation synchronization feature partially reviewed, 96 not yet patch-inspected.
- The 68-file moderation-sync feature offers useful self-maintenance patterns (preserve last-good state on fetch errors, suggestions by default, policy priority, explicit apply/retract, manual edits detach from feed ownership). Its trust and retraction model is not yet fully reviewed; do not implement a reduced importer before closing that review.
- Completed source-backed PeerTube lane: 19/19 substantive dispositions; 13 translation-only rows screened.
- No BE/FE patch is selected from the current Mastodon commits yet. The global corpus remains 1,412 rows across 33 streams with cumulative disposition count unreconciled.

## Final accounting correction and source refresh - 2026-10-20

- Keep the canonical units distinct: 52 behavior lanes; 51 source-backed
  project lanes plus behavior-only FediGroups; 52 mapped repository heads in
  the source census; and one rejected attribution candidate. The rejected
  candidate is not a project or source head.
- The earlier continuation estimate of `13/51` complete and `38` remaining is
  withdrawn. It was inferred from overlapping receipts and is not supported.
  Current unique source-head and patch-review numerators remain unknown until
  commit references are reconciled by repository and full SHA.
- Four non-GitHub current heads were freshly queried in this continuation:
  Mobilizon `f2590486f6ee056f01fa05412a16f9a08c65357e` (Sep. 30), Gancio
  `f5fab326ead2826a669f4a5b37a2f8ca5510a610` (Oct. 19), snac2
  `0c4f33b24c41fe38a5fb8ace5f72faac36577590` (Oct. 17), and Iceshrimp.NET
  `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9` (merged Oct. 17). Review limits
  and dispositions are recorded in
  `UPSTREAM_MATRIX_SOURCE_REFRESH_2026-10-20_BATCH10.md`.
- Five substantive snac2 commits were compared: own-post quoting, a `fseek`
  argument correction, stricter poll-choice parsing, incomplete-token cleanup,
  and hiding cached RSS history. Structured quotes and shared poll validation
  cover the matching local paths; the other changes either have no equivalent
  local mechanism or lack a safe cleanup predicate. No runtime change was
  selected.
- Gancio's current head introduces private event metadata for its plugin/API
  workflow. Unfathomably has no matching plugin metadata contract; no parallel
  key/value store was added. Iceshrimp.NET's head and visible commit subjects
  were refreshed, but its commit-diff page redirects to sign-in, so the
  gamma-aware thumbnail patch remains open.
- The PeerTube and Mastodon scoped counts remain separate from the 1,412-row
  September corpus and from any whole-matrix numerator.

## Book catalogue sanitizer follow-up - 2026-10-20

- Applied Misskey commit `76820f73954169dbe83d6875c095e2f46b50f476`'s
  content-aware HTML-to-text lesson to the BookWyrm catalogue description
  fallback in `BookCatalogueDiscovery`. Remote descriptions now omit the
  contents of script/style nodes rather than only removing their tags.
- Added a focused regression to the existing bounded catalogue-discovery test
  file. The implementation is recorded but has not been run or qualified in
  this batch.
- This closes one local source gap only. It does not close the BookWyrm Series
  actorless-collection workflow, the unresolved microblog.pub head mapping, or
  the aggregate matrix/commit-ledger reconciliation.

## Matrix continuation - 2026-10-20

- NeoDB commit `7c834971285b`: adapted the followed-source recommendation idea
  to local cultural discovery. The BE filters accepted local follows before
  pagination; the FE has an account-gated source switch and requires explicit
  backend acknowledgment. Focused tests were added but not run; no deployment
  is claimed.
- snac2 own-post quoting is already supported by the structured quote composer
  and `QuotePolicy`'s self-author automatic decision. Added a normal-composer
  regression test; it has not been run.
- Misskey PR #18023's remote-to-local Move transfer is already wired through
  the authenticated inbound Move path and shared background worker. Added a
  regression test for opted-in and opted-out local followers; it has not been
  run. No new runtime Move behavior was needed.
- Flohmarkt's latest tag-cloud fix is page-script-specific; our typed local
  discovery/listing path does not mutate that UI. No equivalent source defect
  was identified.
- The matrix remains 52 behavior lanes: 51 source-backed repositories plus
  one behavior-only lane. The September 22-30 corpus remains 1,412 rows across
  33 streams without a deduplicated row-state total. Mastodon Oct 13-20 has 14
  of 103 commits fully dispositioned (89 open); the 2025 slice has 6 of 119
  patch-reviewed (113 open). These scopes overlap and are not additive.
- The old 206-open API/UI inventory remains unverified. Do not present it as a
  current remaining count.

## 2026-10-20 follow-up: counted remainder and media-aware search

### Remaining-work count

- The matrix contains 52 behavior lanes: 51 repository-backed lanes and one behavior-only lane.
- The historical ledger contains 1,412 rows across 33 project/branch streams. Duplicate SHAs and overlapping inventories have not been reconciled, so 1,412 is a row count, not a unique-commit denominator.
- The two explicitly counted open Mastodon windows contain 89 commits from 2026-10-13 through 2026-10-20 and 113 subjects from 2025. These windows are disjoint, giving 202 known open Mastodon items; this is a floor, not the total matrix remainder.
- The PeerTube seven-day lane is dispositioned: 19 substantive commits reviewed and 13 translation-only rows screened.
- A trustworthy total number of remaining unique commits still requires deduplicating the 1,412-row ledger and reconciling the current-head census. Do not report a global completion percentage before that work.

### Material change

- Added has:image, has:video, and has:audio search operators. Database predicates handle either ActivityPub attachment arrays or a single attachment object. With Meilisearch configured, these filters use PostgreSQL search so they apply before pagination and work for older indexed posts without a full index rebuild.
- Added parser and database-search regression coverage. Tests, lint, and deployment have not yet been run; this remains an unqualified source change.

### Next queue

1. Deduplicate the 1,412 audit rows by commit SHA and reconcile repeated project/branch coverage.
2. Close the 202 known open Mastodon items, keeping 2025 and the current-week window separate in receipts.
3. Continue the remaining repository-backed lanes from current upstream heads, recording no-op/irrelevant dispositions as well as implemented changes.
4. Qualify the media search change with focused backend tests and lint before considering it deployable.

## 2026-10-20 follow-up: counted remainder and media-aware search

### Remaining-work count

- The matrix contains 52 behavior lanes: 51 repository-backed lanes and one behavior-only lane.
- The historical ledger contains 1,412 rows across 33 project/branch streams. Duplicate SHAs and overlapping inventories have not been reconciled, so 1,412 is a row count, not a unique-commit denominator.
- The two explicitly counted open Mastodon windows contain 89 commits from 2026-10-13 through 2026-10-20 and 113 subjects from 2025. These windows are disjoint, giving 202 known open Mastodon items; this is a floor, not the total matrix remainder.
- The PeerTube seven-day lane is dispositioned: 19 substantive commits reviewed and 13 translation-only rows screened.
- A trustworthy total number of remaining unique commits still requires deduplicating the 1,412-row ledger and reconciling the current-head census. Do not report a global completion percentage before that work.

### Material change

- Added has:image, has:video, and has:audio search operators. Database predicates handle either ActivityPub attachment arrays or a single attachment object. With Meilisearch configured, these filters use PostgreSQL search so they apply before pagination and work for older indexed posts without a full index rebuild.
- Added parser and database-search regression coverage. Tests, lint, and deployment have not yet been run; this remains an unqualified source change.

### Next queue

1. Deduplicate the 1,412 audit rows by commit SHA and reconcile repeated project/branch coverage.
2. Close the 202 known open Mastodon items, keeping 2025 and the current-week window separate in receipts.
3. Continue the remaining repository-backed lanes from current upstream heads, recording no-op/irrelevant dispositions as well as implemented changes.
4. Qualify the media search change with focused backend tests and lint before considering it deployable.
