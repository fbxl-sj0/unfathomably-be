# Pixelfed current-head review, 2026-11-30

## Scope and result

The bounded Pixelfed inventory is 395 commits: 346 saved-window commits plus 49 commits in the current-head delta through `665d9f9cc4fc63c842f7c89aa938befe212581ee`. The previous 91 reviews remain reconciled by exact SHA and were not reopened. This batch reviewed all 49 new delta SHAs once. The remaining queue is the 255 unreviewed saved-window SHAs.

Eight direct Pixelfed commits map to the delivery circuit already adapted in the canonical BE and deployed to social-a and social-b. The deployment preceded completion of this review receipt; no source changed during this review batch. No SQL migration ran. The BE retry release was `uf-pixelfed-delivery-circuit-20261130T1747Z-be-r1`; its canonical source manifest SHA-256 is `64b80560b99a87436e64aa9d9697566036e5740543a52bba5c18a5d553a94c48`. The full canonical FE release was `uf-pixelfed-delivery-circuit-20261130T1807Z-fe-r1`.

## Adapted commits

| SHA | Upstream change | Local adaptation |
| --- | --- | --- |
| `65badafc5980e1f90af7ec10d1ccf5b199074ac0` | Persist delivery circuit timestamps | Store delivery circuit state in instance metadata without a new table migration. |
| `4686aaac6562adb89dd5de5c2da18ffa0f1c1861` | Add typed instance fields | Read and write the equivalent values through local instance metadata helpers. |
| `662bf8b5997da89c3f199a54b73d99a84c36aed4` | Bound retry backoff and terminal failure age | Use a 24-hour backoff ceiling and seven-day terminal-failure threshold. |
| `c071e62d203479de4a6cc5b7ab344c6eef7ccc08` | Add open, probe, and failed circuit behavior | Gate delivery with persisted state and cross-node probe coordination. |
| `d3ff69827cb5f81c0f54a1338c2980201dfe8b55` | Recover delivery health from inbound activity and centralize sends | Clear stale circuit state on authenticated inbound activity and route sends through the shared publisher worker. |
| `9b2d050c94227011cba1ace40d1428ef5dd1b1e3` | Add admin circuit filters and reset handling | Expose health and reset controls through the local federation health API and admin UI. |
| `c611fbd4002f2992ea25d65e36b0135dfa6083fb` | Report delivery state in admin instance data | Include host, circuit state, failures, and timestamps in the read-only local health resource. |
| `48f95df98f9f9fd34e8bfef04f94026cec040242` | Add reset routes | Provide the equivalent authenticated local reset route and UI action. |

The remaining delivery-host CLI additions were not counted as implemented. The local health page and API provide the operational summary, but there is no matching CLI surface. Pixelfed's account-deletion change avoids queueing work to failed hosts; the local worker gate prevents network sends but does not remove those jobs before enqueue, so that optimization was not credited.

## Other reviewed changes

- Pixelfed's login-block feature adds a new IP, ASN, and country policy with database, controller, route, and admin UI changes. The local BE has no registration-block model or corresponding login policy, so it was reviewed but not migrated as a new product feature.
- Its Accept and Undo patches accept ActivityPub reference shapes already handled by the local `ObjectID` caster and validators.
- RFC 9421 HTTP Message Signatures and the base58btc/base64url key forms are already supported in the local BE; no duplicate implementation was made.
- Status-card HTML escaping and story text sanitization have local equivalents through React text rendering and DOMPurify at API/render boundaries.
- PHP memory-limit handling, Laravel/libvips image processing, Pixelfed generated bundles, and PHP-specific CI/dependency updates have no direct transfer to the local BE/FE build and runtime boundaries.

The full per-SHA decisions, paths, and dispositions are in `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Pixelfed-review-2026-11-30.tsv` (49 rows, 8 implemented). No tests were run for this documentation and review batch.

## Matrix after this batch

Counts are total / reviewed / implemented / remaining. Non-ActivityPub Discourse stays excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 140 | 8 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,533** | **110** | **723** |

Pixelfed remains the smallest open project at 255 commits; Fedify follows at 468.
## Saved-window batch 1, 2026-11-30

Thirty exact-SHA candidates from the saved Pixelfed window are now reviewed. The combined Pixelfed receipt contains 79 unique rows: the prior 49 current-head rows and these 30 saved-window rows. The 91 earlier reviews remain disjoint and were not reopened.

The IP-data and registration-block branch adds imported country/ASN datasets, signup-network collection, abuse-report display, and network-based registration controls. It introduces a separate moderation and personal-data feature with no local model or admin policy, so it was not migrated. Pixelfed's per-profile collection privacy adds a `canCollect` policy and federation state, but the local product has no user-created Pixelfed collection feature. Both were reviewed as new features, with no implementation credit.

The followers-only comment visibility fix is already covered by the local context and descendant endpoints, which apply per-status visibility checks before the status view renders replies. Docker image, FFmpeg, PostgreSQL test-matrix, CodeQL, generated bundle, and test-only commits had no direct runtime change to transfer.

Pixelfed now stands at 395 total / 170 reviewed / 8 implemented / 225 remaining. The remaining 225 are all saved-window SHAs. No runtime source changed and no tests were run in this review batch.
## Pixelfed saved-window review batch 2, 2026-11-30

Thirty additional saved-window SHAs were reviewed. The combined exact-SHA receipt now contains 109 unique rows: 49 current-head commits and 60 saved-window commits. The prior 91 dispositions remain untouched. Eight implementation credits remain the eight delivery-circuit commits already deployed; this batch added no implementation.

Pixelfed collection v1.2 is a separate collection feature with no local counterpart. The Delete-worker spoof protections are already enforced by the local DeleteValidator ownership checks. Invite and registration endpoint hardening has no matching local feature or route. Test-only, testability, CI, and merge-only commits did not transfer production behavior. No runtime source changed and no tests were run in this review batch.

The receipt SHA-256 is `A5CF7CAC23E0423D6B5E4E316785C73E4D5D64FEFB635BBF42AAD1B7B2BB07B0`.

Pixelfed now stands at 395 total / 200 reviewed / 8 implemented / 195 remaining. Overall, the scoped matrix stands at 2,256 total / 1,593 reviewed / 110 implemented / 663 remaining. The exact remaining Pixelfed SHAs are still the smallest open project; Fedify follows with 468.

## Pixelfed saved-window review batch 3 and adaptation, 2026-11-30

Thirty more exact-SHA candidates were reviewed after confirming zero overlap with the prior 109-row receipt or the older 91-row reconciliation. The combined receipt now has 139 unique rows; the prior records were not reopened. The batch receipt is `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Pixelfed-review-batch-3-2026-11-30.tsv`, SHA-256 `63A30CFFC22A569ECD68EE976014119B8CC0DB2042F92DC6308752E9A53A2AF7`. The combined receipt SHA-256 is `BFD51FFBAC9100D3A16360A43C20700FAA3CCE51AA98FF75364F9222C7254517`.

The Pixelfed Collections v1.2 work, admin shadow filtering, and IP/username registration-block policy have no matching local models or product features. Its report cleanup changes conflict with local report snapshots that persist after object deletion. Existing report-side account deletion is partially covered locally. Tests, generated Pixelfed bundles, and PHP-specific workflow/dependency changes did not transfer.

One change was adapted: Pixelfed commit `b375e6f3cc35f452e8959a218426ee95fb930a05` adds staff search by biography and Website fields. The local Mastodon Admin Accounts API now accepts `bio:<text>` and `website:<pattern>` search prefixes. It uses parameterized matching, escapes SQL wildcard characters, and treats `*` as the explicit wildcard. The FE search hint documents both prefixes. No database migration was needed.

The BE change compiled with warnings treated as errors and passed the production runtime check on both nodes. The FE locked install and build completed; Yarn reported existing peer-dependency warnings. No tests were added or run. BE release `uf-pixelfed-admin-profile-search-20261130T1925Z-be-r1` and FE release `uf-pixelfed-admin-profile-search-20261130T1941Z-fe-r1` are live on social-b and social-a. Both nodes report ready with two cluster members, healthy database/media checks, matching canonical source manifests, and no new warning journal entries. The FE cross-route check confirmed matching manifest hashes for the entry, service worker, lazy chunk, stylesheet, and HTML across both nodes and the public site. Scoped rollback archives remain on both nodes; temporary staging files were removed.

## Matrix after batch 3

Counts are total / reviewed / implemented / remaining. Non-ActivityPub Discourse stays excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 230 | 9 | 165 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,623** | **111** | **633** |

Pixelfed remains the smallest open project at 165 commits, followed by Fedify at 468. Continue with the next 30 exact-SHA-disjoint Pixelfed candidates.

## Pixelfed saved-window review batch 4, 2026-11-30

Thirty further exact-SHA candidates were reviewed. The batch had zero overlap with the prior 139-row receipt or older 91-row reconciliation. The combined receipt now has 169 unique rows; this batch receipt SHA-256 is `F7FB0EF9F598B5F3CD279C81E16AC7A849FA59D4DEFD9C98A280031AB5A37DAD`, and the combined receipt SHA-256 is `9C884506A09D889E737C790AE830BCB584833A4FEDA38E8373E63542D55C9865`.

Pixelfed's public-config CORS headers are already supplied by the local endpoint-wide `CORSPlug`, so that change and its merge wrapper need no adaptation. Registration-block UI, IP/username bans, and block-list import/export have no local policy model. The remaining commits are test-only, compiled assets, Docker workflow pins, or Pixelfed-specific language catalogs. No runtime source changed and no tests were run.

Pixelfed now stands at 395 total / 260 reviewed / 9 implemented / 135 remaining. Overall, the scoped matrix stands at 2,256 total / 1,653 reviewed / 111 implemented / 603 remaining. Continue with the next 30 SHA-disjoint Pixelfed candidates before moving to Fedify.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 260 | 9 | 135 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,653** | **111** | **603** |

## Pixelfed saved-window review batch 5, 2026-11-30

Thirty further exact-SHA candidates were reviewed with zero overlap against the prior 169-row receipt or older 91-row reconciliation. Each commit changes a single Pixelfed `lang/<locale>/web.php` catalog. These message keys and translations are project-specific and do not transfer to the local catalog. No runtime source changed, no implementation credit was added, and no tests were run.

Batch receipt SHA-256: `E4ADF09F4CC6B2495209260219151FD56915C5AEAE167A08B40C3CD86CC4D40A`. Combined receipt: 199 unique SHAs, SHA-256 `E4EC8E3C6359757082717955675617E1856E3A83E0BDD37B690256B7BC3EA34F`.

Pixelfed now stands at 395 total / 290 reviewed / 9 implemented / 105 remaining. Overall, the scoped matrix is 2,256 total / 1,683 reviewed / 111 implemented / 573 remaining. Pixelfed remains the smallest open project; continue with its next 30 SHA-disjoint candidates.

## Pixelfed saved-window review batch 6, 2026-11-30

Thirty SHA-disjoint candidates (candidate rows 151-180) were reviewed. The combined receipt now has 229 unique SHAs; the older 91-row reconciliation and all earlier receipt rows remain untouched. Batch receipt SHA-256: `8C3D8BA0C13CFE3E8D27DA230FDABB604D1EB70ED653FB1677B8F300A3D2B0FB`. Combined receipt SHA-256: `23874D03B6305E5977673C3C4C39CBD5B768D6F92BBE3F9E411CED89814AC1CD`.

The batch contains 25 language-catalog-only commits, which do not transfer because the message keys and context are Pixelfed-specific. Pixelfed's guest landing redesign is partially covered by the local banner, community timeline, configured About content, and signup/discovery panels; no visual replacement was selected. Registration-block enforcement has no matching local policy or model. Generated assets and the import-order lint commit add no portable behavior. No runtime source changed and no tests were run.

Counts are total / reviewed / implemented / remaining. Non-ActivityPub Discourse remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 320 | 9 | 75 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,713** | **111** | **543** |

Pixelfed has 75 commits remaining, followed by Fedify with 468.

## Pixelfed saved-window review batch 7, 2026-11-30

Thirty SHA-disjoint candidates (rows 181-210) were reviewed, bringing the combined Pixelfed receipt to 259 unique SHAs. The 20 registration-block component commits are ancestors of merge `f854c59899bcbc0c1b3ae0a0d22fec0bb0abf3cd`, whose feature review was already recorded in batch 6; no component patch was reopened. The C2PA branch adds image-manifest inspection, remote declarations, optional signing, a credential table and migration, drivers, and ActivityPub/API fields. The local BE has no matching credential schema, verifier, or trust policy, so this separate feature was not adapted. No runtime source changed and no tests were run.

Batch receipt SHA-256: `980A4714E0246C418F2B40DC59AEEE2BE53F5CEAE67DAF7287C8F8D5219C86C6`. Combined receipt SHA-256: `75518C7931486829AB853AABFCE45DBBD5C85E70C441689BCCE96D04DF0A9969`.

Counts are total / reviewed / implemented / remaining. Non-ActivityPub Discourse remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 350 | 9 | 45 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,743** | **111** | **513** |

Pixelfed has 45 commits remaining, followed by Fedify with 468.

## Pixelfed saved-window review batch 8, 2026-11-30

Thirty SHA-disjoint candidates (rows 211-240) were reviewed, bringing the combined receipt to 289 unique SHAs. Four C2PA component commits reuse the merge review from batch 7. The remote-status purge is a separate destructive retention feature; curated-registration email has no local workflow; the private-CIDR exception would broaden the local outbound HTTP boundary. Pixelfed's MAU change is already covered by local last-active-only counting. No runtime source changed and no tests were run.

The `#7931` merge includes previously reviewed delete-audience SHA `6363bedf34937a1a0e223ba8a2ba137640e31e24` and pending signature SHA `ea65a1a12a17f3166ca4669987cb1b19ab1ac1e8`. The first SHA remains in the older reconciliation and was not recounted; its patch was mistakenly reopened before the receipt check. The signature SHA and PHP 8.5 config child `f414708f0876a5b2f9942f458843bb0a06fa0ab8` have been inspected once and must be dispositioned from this evidence when their candidate rows are reached.

Batch receipt SHA-256: `3091FB87BB3698CBCC975F12D681F62E22530AE8599185BB558B12E1EDB1DDA2`. Combined receipt SHA-256: `765E3036A661AF1BDA54E02B59D3289043EA0A69CF6D77098F1B3B8027E1FB2F`.

Counts are total / reviewed / implemented / remaining. Non-ActivityPub Discourse remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 380 | 9 | 15 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,773** | **111** | **483** |

Pixelfed has 15 commits remaining, followed by Fedify with 468.

## Pixelfed saved-window review batch 9, 2026-11-30

The final 15 SHA-disjoint candidates (rows 241-255) bring the Pixelfed receipt to all 304 previously unreconciled saved-window commits. Ten are locale-only updates, two are CI maintenance, one is generated localization output, and one is PHP runtime configuration. The signature child reuses its earlier merge comparison: local malformed legacy signatures are rejected before queueing and RFC9421 verification is already supported, so the legacy-only gate is not portable. No runtime source changed and no tests were run.

Batch receipt SHA-256: `E86EE7577CDF71F2D0EC0F74F187CE936C5E2F05BC2FC42EC4A3BE6333675037`. Combined receipt SHA-256: `D7BB035422ED04C8606C7F8A789A2D3EB0C6FC87AEE720FBBCE4FFEB2513AD3E`.

Counts are total / reviewed / implemented / remaining. Non-ActivityPub Discourse remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,788** | **111** | **468** |

Pixelfed is closed. Fedify is next with 468 commits remaining.
