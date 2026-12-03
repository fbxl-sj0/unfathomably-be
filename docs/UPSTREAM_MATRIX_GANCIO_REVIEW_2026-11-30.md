# Gancio review, 2026-11-30

## Window and result

- Official `main` was verified at `7974ff26f04c14dd74f1b9bccf01def1c9698337`.
- The saved matrix window ended at `d2bde631bcdd5cc9b632a30707b3a56a4f1a31fb`; 33 commits follow that head.
- All 33 new SHAs had zero hits in the existing canonical review documents and receipt files before review. All 33 are now dispositioned in `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Gancio-review-2026-11-30.tsv`.
- New-window result: 33 reviewed, 0 implemented, 0 remaining. No runtime source change resulted.

## Findings

Gancio added a public directory of community-selected venues, backed by a new `Place.listed` field, a listing endpoint, and an admin switch. The local event API carries location data inside each event's ActivityStreams location object. It has no standalone venue entity, admin catalogue, or venue directory. A port would therefore add a new product flow and database model rather than repair a corresponding local gap.

Gancio's federation change now checks HTTP failure status before looking for a JSON response, retries selected temporary statuses, and respects `Retry-After`. The local ActivityPub publisher already routes status responses through its failure classifier without requiring a JSON content type. It retries 408, 425, 429, and server failures, uses bounded `Retry-After` for 429, and treats 401 as terminal after its signature-negotiation attempt. No behavior was missing to port.

The other changes concern Gancio's Vue/Sequelize plugin settings, place UI, locale catalog, export page, and Nuxt typecheck tooling, or are documentation and merge commits. They have no matching local owner or identified defect. The upstream dependency lock refresh is tied to Gancio's package graph and was not copied.

## Prior-window accounting

The saved prior Gancio count remains 118 total / 38 reviewed / 6 implemented / 80 remaining. All 38 prior review credits are identity-resolved in existing receipts: 31 Gancio commit links and two exact-SHA no-transfer table rows in the matrix, plus five exact release-note SHA rows. The separate JavaScript lock disposition overlaps one of those matrix-linked commits. These 38 unique SHAs all occur in the prior 118-commit inventory; no prior patch was reopened. The new 33-commit window is exact-SHA checked and does not overlap those prior commits.

## Current matrix checkpoint

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 71 | 6 | 80 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total in scope** | **2,143** | **1,099** | **100** | **1,044** |

Non-ActivityPub Discourse remains excluded. Gancio remains the smallest open project at 80 commits; continue its older unreviewed portion before advancing to BookWyrm.

No FE or BE runtime source changed. No build, test, or deployment was needed for this review-only result. The dirty canonical trees and live services were left untouched.


## Older Gancio window closeout, 2026-11-30

The original 118-commit Gancio window is now fully dispositioned. Its 38 prior exact-SHA receipts were reconciled against the inventory, and the remaining 80 unique SHAs were reviewed once and added to the Gancio receipt. Together with the separate 33-commit current-head slice, coverage is 151/151 with no duplicate SHA in the receipt set.

The 80-row batch contains 25 merge-only integrations, 12 documentation or release rows, 12 changes already covered by canonical behavior, and 31 changes with no direct local counterpart. The query fixes target Gancio's Sequelize schema, calendar import and recurrence depend on product flows the local app does not have, and the remaining UI/tooling work belongs to Vue, Nuxt, or Gancio's plugin system. No new transfer was justified. The Gancio implementation count remains six.

The security review found local equivalents for actor-origin containment, ActivityPub key ownership, private-address refusal, redirect-header handling, and closed-registration/email-change flows. Gancio's global blocked-actor flag differs from local per-user blocks. Its own-host non-default-port rule also has no safe one-to-one mapping to the active-active local topology, which accepts custom federation ports for peers. Those rules were not transplanted.

The exact old-window rows are in rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Gancio-review-2026-11-30.tsv. Existing 38 receipts remain in the matrix and release-note receipt source. Official Gancio main remains 7974ff26f04c14dd74f1b9bccf01def1c9698337.

## Current matrix checkpoint after Gancio closeout

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total in scope** | **2,143** | **1,179** | **100** | **964** |

Non-ActivityPub Discourse remains excluded. Gancio is closed. BookWyrm is now the smallest open project at 103 remaining.

No BE or FE runtime source changed in this Gancio batch, so no build or rollout was needed. Direct /readyz checks returned HTTP 200 on social-a and social-b; each reported ready and two connected nodes. The existing R536 full canonical FE artifact is still live: public index, service worker, entry bundle, About chunk, and boot CSS all returned HTTP 200 and matched the R536 manifest hashes. Both nodes are undrained. No tests were run.
