# Upstream matrix work queue, 2026-10-20

This is a measured queue, not a completion claim. Counts from overlapping
review windows must not be added together, and an unmatched historical commit
is not automatically an unresolved defect.

## Scope and reliable totals

- The compatibility inventory contains 52 behavior lanes: 51 source-backed
  projects and the FediGroups behavior-only lane.
- A reliable whole-matrix completion percentage is not yet available. Review
  receipts are not consistently joined to each lane by canonical repository
  URL and full commit SHA. Earlier lane totals are superseded until that join
  exists.
- The 2026-09-22 through 2026-09-30 historical corpus contains 1,412 unique
  repository/SHA rows. Eight now have exact repository/SHA reference joins;
  1,404 remain unmatched. These are reconciliation candidates, not 1,404
  confirmed open changes.
- The latest head-discovery checkpoint recorded 50 source results for 51
  source-backed lanes, with microblog.pub unresolved. This continuation
  confirmed the official SourceHut `v2` feed and head, so all 51 source-backed
  lanes now have a source/head reference when the existing Owncast receipt is
  retained without rechecking. This is not patch-review completion.

## Prioritized remaining work

| Priority | Work item | Count | Completion condition |
| --- | --- | ---: | --- |
| 1 | Join current source heads to patch-review receipts by canonical repository and full SHA | 51 heads | Every source-backed lane has a current SHA and a patch disposition or explicit access blocker |
| 2 | Reconcile the historical 2026-09-22..30 corpus against all review receipts | 1,404 unlinked rows | Each row is joined to a disposition or classified as out of scope; no assumption that all need code changes |
| 3 | Reconcile the Mastodon 2026-10-13..20 patch ledger | Last reconciled: 7 full, 1 partial, 95 untouched of 103 | Join later SHA-level reviews to the baseline, then report the actual open set |
| 4 | Complete the separate Mastodon 2025 patch audit | 113 of 119 commits open | Each remaining SHA has a patch-level disposition |
| 5 | Qualify Fedify-derived WebFinger malformed-body regressions | 2 cases | Verify array and literal `null` response bodies remain rejected; BE test execution is blocked by the Windows `majic` dependency's POSIX header requirement |

The PeerTube seven-day slice is closed: 19 substantive changes and 13
translation-only changes, all dispositioned. It is not included in the open
counts above.

## Current-head review progress in this continuation

Five additional project heads were checked. This is a scoped batch and does not
replace the 52-lane source/SHA join.

- PieFed `rimu/pyfedi`, `0bbd7c15fca7b15c3509500b0ec6bc3765b9a0b9` (2026-10-20):
  its RSS change emits a `lemmy-link` community category alongside the display
  name. No direct port was selected: current Unfathomably user feeds do not
  carry a guaranteed canonical Lemmy-facing community URL, and substituting an
  ActivityPub actor ID would mislabel the category.
- Pleroma `pleroma/pleroma`, `687fa6e1b222ec3ebd1d7eb400b579ea86333312`
  (2026-10-04): install-documentation clarification only; no backend change.
- Sharkey `TransFem-org/Sharkey`, `752a392d3b0fc1d98d1909864e1520f5ac0935af`
  (2026-10-14): Node, pnpm, and Node type-definition toolchain bumps only; no
  federation behavior to port.
- Streams `streams/streams`, `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`
  (2026-08-14): group-related JSON sanitization cleanup. Unfathomably stores
  validated ActivityPub structures as structured JSON and sanitizes rendered
  HTML at presentation boundaries, so no equivalent escaping change is needed.
- Iceshrimp.NET `iceshrimp/iceshrimp.net`,
  `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9` (merged 2026-10-17; author date
  2026-10-04): the head is within the seven-day window by merge date. The
  gamma-aware thumbnail change was patch-reviewed and implemented in the BE;
  other recent diffs remain unavailable through the sign-in-redirecting diff
  route. Do not count the full head window as reviewed.

- microblog.pub `~tsileo/microblog.pub`, branch `v2`, head
  `9c8693ea555d6363c8e56798df640489fa6b4f44` (2023-07-14): official RSS
  identifies the latest entry as “Quick hotfix for retries.” The commit diff
  could not be retrieved from SourceHut in this environment, so the behavior
  remains unreviewed rather than guessed.

The FE group-create request-body defect discovered during this audit was fixed
and its focused tests and ESLint check passed. Its behavior is recorded in the
FE changelog.

The GoToSocial-inspired `relation:following` and `relation:followers` search
operators are present in the backend parser, relationship subquery, and
Meilisearch fallback. Regression coverage for parsing, authenticated result
filtering, and anonymous-user refusal has now been added. The focused Mix test
did not reach ExUnit. A temporary short-path mapping avoided the recursive
Makefile path-splitting failure, but compilation stopped at `majic` because
this Windows C toolchain lacks POSIX `arpa/inet.h`. No test pass is claimed.

## Next execution order

1. Normalize the 51 source-backed current heads and patch receipts by full SHA.
2. Reconcile the historical SHA corpus against repository-aware receipts,
   preserving unmatched rows as candidates rather than unreviewed commits.
3. Reconcile the seven-day Mastodon SHA list, then continue the separate 2025
   queue in bounded patch-level batches.
4. Revalidate the 206 API/UI candidates against current source and runtime
   behavior instead of treating them as defects.
5. Spend implementation time on confirmed applicable changes, then qualify
   them on a supported runner.

No Owncast source or compatibility-status work is pending in this queue.

## Reconciliation update, 2026-10-20

- microblog.pub head `9c8693ea555d6363c8e56798df640489fa6b4f44` was fetched
  from the official SourceHut Git endpoint and reviewed. Its retry cap uses an
  upper-bound check already present in the local remote-fetch terminal path;
  no direct code change is warranted. The prior claim that its patch was
  unavailable is superseded by `UPSTREAM_MATRIX_SOURCE_REFRESH_2026-10-20_MICROBLOG-PUB-RETRY.md`.
- The two Fedify behavior checks are dispositioned in
  `UPSTREAM_MATRIX_SOURCE_REFRESH_2026-10-20_FEDIFY-DISPOSITION.md`: context
  replay has no matching JSON-LD expansion path, and WebFinger array/null
  bodies are already rejected with focused regressions. Only the two-case
  qualification remains; the Windows native dependency prevents BE test
  execution here.
- WriteFreely commits `b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89` and
  `5d1bc057e86aafb6888bf301376b46ea5e0620e7` were compared with the local
  address and transport boundaries. The BE rejects IPv6 transition/tunnel
  ranges, pins the validated numeric destination across Gun, Finch, and
  Hackney paths, rechecks redirects, and caps redirect chains at five. No
  additional runtime patch is justified; see
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_WRITEFREELY_SSRF.md`.
- Pixelfed commits `5a3b6345635fc7812a89395683d23368c22c6e83`,
  `949ce8310af8abcebc0b8232f34df2d09711d914`, and
  `961997b2098dc7e51428809fc62fda25dddde689` were dispositioned in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_PIXELFED.md`. Same-host actor
  spoofing is already rejected, with an explicit regression added; the other
  changes target worker loops absent from this BE. The new regression remains
  unqualified on this Windows toolchain.
- These dispositions do not close the 51-lane current-head receipt join or
  the historical rows that still lack an exact repository/SHA match.

## Canonical-forge head refresh, 2026-10-20 continuation

- Refreshed the eight remaining repositories from the older GitHub-404 mapping
  set. Together with the prior nine alternate-forge lookups, all 17 historical
  source mapping failures now resolve to canonical repositories and heads.
- Current exact heads were rechecked for Forgejo, both Iceshrimp projects,
  Mobilizon, PieFed, Pleroma, Sharkey, and both Streams release/dev branches.
  Iceshrimp, Mobilizon, Sharkey, and Streams heads match existing receipts;
  they were not counted as new reviews.
- New PieFed head `ffb449c31f1fe871579ed653f5d1b79666e92371` adds an
  `og_image_url` post-creation API field. No direct port was selected: local
  link cards already derive and proxy metadata, while arbitrary API-supplied
  remote images introduce a separate trust boundary and are not an ActivityPub
  behavior. The exact rationale is in the refreshed head crosswalk.
- Forgejo's new head is an Xorm dependency bump; Pleroma's is documentation;
  neither adds transferable federation behavior.
- The stale mapping failures are cleared, but the source-catalog/lane identity
  mismatch and full current-head SHA-to-receipt join remain open. No product
  code, test, build, lint, or deployment changed in this audit batch.

## Mastodon rolling-week receipt update, 2026-10-20

- Re-queried the exact rolling interval 2026-10-13 23:40:39 UTC through
  2026-10-20 23:40:39 UTC: 110 Mastodon commits.
- Before this batch, 17 full SHAs had exact matches in the dedicated
  patch-review files. Five additional in-window commits now have dispositions
  in UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MASTODON_WINDOW_BATCH.md.
  That gives 22/110 with dedicated patch-review receipts and 88 without a
  dedicated-file match. An absent receipt match is not proof that the patch was
  never screened or that it contains a defect.
- The five dispositions cover an already-fixed and tested search-results
  visibility condition, non-equivalent pending-follow/chat policy, existing
  Shift-click menu behavior, a different local nested-quote display model, and
  a Mastodon-only email template interpolation.
- Focused FE search-results test passed (1 file, 1 test). No product source or
  changelog changed. The full current-head, 1,412-row historical, Mastodon
  2025, and stale API/UI queues remain separate and unreconciled.


## Mastodon rolling-week superseding count, 2026-10-20

- Refreshed at 2026-10-20 23:43:58 UTC: the exact rolling seven-day window contains 110 commits.
- The initial 17 exact review-file matches plus seven newly dispositioned in-window SHAs yield 24/110 dedicated patch-review receipts. The remaining 86 are unmatched to dedicated files, not confirmed unreviewed defects.
- The seven dispositions and evidence are in UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MASTODON_WINDOW_BATCH.md. The focused FE search-results test passed 1/1; quoted-status interaction tests passed 6/6.
- This supersedes the earlier 22/110 and 88-unmatched snapshot in this queue. Other matrix queues remain separate and unreconciled. No runtime source, changelog, build, deployment, or .41 service changed.

## Superseding progress update (2026-10-20)

- Rolling Mastodon interval: 2026-10-13 23:43:58Z through 2026-10-20 23:43:58Z; 110 commits.
- Dedicated SHA receipts: 30/110; 80 still unmatched. These are not confirmed open defects.
- Six SHAs received patch-level dispositions in the batch receipt; one led to a canonical FE fix for the previously inert system-font preference, with 2/2 focused tests passing.
- Other tracked queues remain independent and overlapping: 52 behavior lanes (51 source-backed, one behavior-only); 1,412 Sep 22-30 repo/SHA identities with 1,404 unmatched to the partial index; 113/119 Mastodon-2025 items open; 206 stale/unvalidated API/UI candidates; PeerTube 19 substantive reviews complete and 13 translation-only changes tracked separately.
- Do not sum these queues. Owncast is closed and excluded from remaining work.
- No live deployment occurred in this update.
## Denominator reconciliation (2026-10-20)

Do not sum these overlapping queues:

- Federation behavior matrix: 52 lanes. The lane inventory is finite, but current-head completion is not yet trustworthy because the source/head crosswalk reports 50 concrete heads while the mapping notes disagree about one source-backed lane; FediGroups remains behavior-only/unverified source attribution.
- Source inventory: 53 raw rows, comprising 52 mapped repositories plus one unverified FediGroups candidate.
- Mastodon rolling 7-day window (2026-10-13T23:43:58Z through 2026-10-20T23:43:58Z): 110 commits; 34 exact-SHA dispositions; 76 unmatched.
- Mastodon 2025 history: 119 tracked commits; 113 still open in the historical audit.
- Historical matrix ledger: 1,412 commit rows across 33 streams; unique-SHA and reviewed/unreviewed totals are not reconciled, so 1,412 is a row count, not a remaining-work count.
- The separate 206-item API/UI queue is stale/unvalidated and is not counted as confirmed defects.

Next concrete work: reconcile the missing current-head/source join, then continue the 76 unmatched rolling-week commits and the 113 open 2025 Mastodon commits in separate batches. Do not reopen closed Owncast work.

## Reference-index measurement correction (2026-10-20)

The new read-only `build_scripts/unfathomably-matrix-reference-index-report.ps1` ran successfully against `UPSTREAM_MATRIX_SHA_REFERENCE_INDEX_2026-10-19.tsv` and reported 221 rows / 221 unique SHAs, 210 rows missing repository identity, 11 rows with identity across only 5 distinct repository values, 29 rows missing patch-review document references, and no duplicate SHA groups. These are inventory-quality counts, not open-work counts. The independent 53-row repository inventory and 52 behavior lanes remain separate; the 50 recorded current-head results cannot yet be reliably joined against this 221-row SHA index. Replace any interpretation that the remaining discrepancy is only one source/head row with this explicit 210-row missing-identity finding.

## Current-tip refresh, 2026-10-20

- Refreshed 12 tips across PeerTube, Funkwhale, Friendica, Pixelfed, WordPress ActivityPub, Misskey, NeoDB, BookWyrm, Mobilizon, Hubzilla, Vervis, and WAFRN. Five exact new patches were dispositioned; seven matched prior receipts. Do not add this to the 50-current-head count as new matrix coverage without joining full repository/SHA rows.
- The latest NeoDB recommendation-source/dismissal API has no direct local recommendation feed; existing FE dismissal handling already covers NeoDB activities. Source-separated book recommendations remain a product opportunity, not an API port.
- GoToSocial's search overhaul remains partially reviewed. Its FTS architecture is not ported; date and field-specific content filters require a correct published-time and indexed-query design.
- No product code changed in this refresh. Keep the 52 behavior lanes and the unresolved source/SHA denominator active.

## Current-head progress (2026-10-20 follow-up)
Five additional distinct project heads were refreshed after Batch 2 (NodeBB,
Lemmy, Fedify, Ghost ActivityPub, and Diaspora); PeerTube and WordPress
ActivityPub returned the same heads already recorded there.

Two exact patch behaviors are already present in the BE: NodeBB singleton Emoji
tag normalization and WordPress-style rejection of unusable remote attachment
records. This closes those commit rows without duplicating product code. The
WordPress excerpt behavior is platform-specific. Four review items remain open:
Mastodon malformed WebFinger subjects, Ghost delete-error response disclosure,
Fedify's authentication/context replay architecture, and Lemmy per-community
vote policy.

Do not collapse these into the total matrix denominator. The 52 behavior lanes,
1,412 historical rows across 33 streams, 113 unmatched Mastodon 2025 rows,
76 unmatched rolling-seven-day Mastodon commits, and 206 stale API/UI candidates
are overlapping inventories. A unique remaining-commit total is blocked by the
incomplete SHA-to-repository-to-receipt join.

## Count reconciliation correction (2026-10-20)
Supersedes the rolling-window and denominator phrasing in the immediately
preceding follow-up: 110 API results, a 103-commit checkpoint, and 7/103 versus
14/103 progress receipts conflict pending exact-SHA reconciliation. Do not
claim 76 unmatched. The Mastodon 2025 113/119 figure means previously marked
open, with six dispositions still requiring evidence reconciliation.

The 1,412 historical corpus (8 matched, 1,404 unmatched against the partial
reference index) and the separate 221-SHA index (210 missing repo identities)
are different populations. The matrix has 51 source-backed heads discovered
plus one behavior-only lane; the prior seven API lookups refreshed known heads
and do not increase that discovery count.

Fedify context replayability is already dispositioned as no direct port for
the JCS/no-arbitrary-context verifier. Array/null WebFinger shapes are already
rejected, with focused qualification pending. The separate blank-WebFinger-
subject and actorless FeatureRequest/authentication cases remain open.

## Patch review progress, 2026-10-20

- Mastodon malformed WebFinger subject commit
  `be62bb07b306b17b2cd7298f5008d9886e337cfb` is now patch-reviewed and
  implemented in `ActivityPub.make_user_from_nickname/1`. Its focused test is
  added but awaits a supported BE test runner; do not count it as qualified.
- Keep the 113/119 Mastodon-2025 figure unchanged until this SHA is joined to
  that exact corpus. Six prior dispositions still need evidence reconciliation.
- Remaining work is non-additive: 51 current source-backed heads need exact
  receipt joins; 1,404 historical rows remain unmatched to the partial index;
  the rolling Mastodon week has 110 API results versus a 103-row checkpoint
  and conflicting receipt counts; 206 API/UI candidates are stale and
  unvalidated. None of these counts is a confirmed defect total.
- Do not repeat the Owncast review; it is not a remaining queue item.

## Current-head follow-up, 2026-10-20

- One Mastodon malformed-WebFinger patch now has a local implementation and
  exact-SHA receipt, but remains unqualified and is not deducted from the
  113/119 snapshot until corpus membership is joined.
- Ghost's generic-500 behavior is already satisfied locally; no code change.
- Fedify's direct HTTP-signed actorless FeatureRequest security invariants are
  already covered. Actorless proof-only/relayed delivery remains unsupported
  pending a safe principal-authentication design.
- Lemmy per-community vote settings remain the next cross-layer product
  candidate. No current-head or historical denominator is reduced by these
  dispositions.
- The counts remain non-additive: 52 lanes, an incomplete 51-head receipt join,
  1,404 historical rows unmatched to the partial index, unresolved Mastodon
  rolling-week SHA conflicts, 113/119 prior Mastodon-2025 open labels, and 206
  stale API/UI candidates.
