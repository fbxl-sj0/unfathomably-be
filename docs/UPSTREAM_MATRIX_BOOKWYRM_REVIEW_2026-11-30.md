# BookWyrm upstream review and migration, 2026-11-30

## Scope and accounting

The saved BookWyrm window contained 109 commits. The current official `main` inventory adds 17 unique SHAs through `417ccee31c298142054d2c4022549494136cd597`, for 126 commits total. Six exact-SHA reviews from the prior pass were retained without rereading. The 103 previously unreviewed commits plus the 17 new commits were reviewed once in this pass. The 126-row receipt contains 126 unique SHAs.

| Disposition | Commits |
| --- | ---: |
| Prior exact-SHA review retained | 6 |
| Merge wrapper only | 26 |
| Locale-only | 49 |
| Not applicable to this codebase | 43 |
| Already covered locally | 1 |
| Adapted and implemented | 1 |
| **Total / reviewed** | **126** |

BookWyrm is closed at 126 total / 126 reviewed / 1 implemented / 0 remaining. The non-ActivityPub Discourse project remains out of scope.

## Migrated change

Upstream `347f0527abd9148683edd5f07cc131d21050db56` keeps all known book identifiers visible. The local catalogue already stored BNF, LibraryThing, and VIAF values, but its search-result details showed ISBN and a VIAF authority link only. The FE now renders BNF ID, LibraryThing key, and VIAF ID as plain text alongside the existing identifier details. This uses the existing bounded fields and avoids treating imported identifiers as markup or links.

Changed canonical FE files:

- `src/features/native-federation/book-catalogue-panel.tsx`
- `CHANGELOG.md`

No backend source change was needed. Other BookWyrm commits concerned Django-specific work/shelf relations, author and series routes, server templates, or infrastructure that has no matching local owner; those were recorded by exact SHA in the review receipt.

## Build and production receipt

The canonical FE v3.9.0 was built once with Node v24.16.0 and Yarn 4.18.1. The immutable install and production build completed. Existing eslint peer-range warnings were reported during install. Tests were not run.

Artifact `uf-bookwyrm-347f0527-20261130T1320Z-fe` was installed on social-b, then social-a, at `/opt/pleroma/instance/static`. The overlay wrote 884 files per node, added 801 hashed paths, and backed up 83 changed existing files per node. It retained 801 old hashed paths for rollback safety. No backend restart or migration was performed.

The feature bundle returned directly by both nodes matched the release manifest: `packs/js/book-catalogue-panel-BE35yKIb.js`, 18,743 bytes, SHA-256 `38bf7bc384bd1238aa0800c7d0d593ff6aad3d02544f1be24cf057a660d4dcb6`. The public index, service worker, entry bundle, About chunk, and boot CSS also matched the manifest. Public `/healthz` was alive, and both direct `/readyz` responses were ready with two connected nodes. Since rollout, social-b had 765 service log lines and social-a had 662; each had zero error-priority lines, HTTP 500 candidates, static asset misses, or controller error candidates.

Scoped rollback archives remain at `/var/backups/unfathomably/uf-bookwyrm-347f0527-20261130T1320Z-fe-fe` on both nodes. Social-b archive SHA-256: `b3ed78eb296302283233f4ba16e827c9e7242d6e612396bdddde6285f2291a6f`; social-a archive SHA-256: `04b86a3c7a55273c332fc3842b7ae55e742765b178965e79459843525bdc3a71`. Both rollback manifests have SHA-256 `1d7a0350895e69c041543e062603982e22077fc4a63d884368c5c370b3b6e2e5`. Temporary upload and staging directories were removed after verification.

## Matrix after closeout

Counts are Total / Reviewed / Implemented / Remaining. Discourse counts include ActivityPub changes only.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total in scope** | **2,160** | **1,299** | **101** | **861** |

Bonfire is next with 138 remaining. The exact-SHA review receipt is `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/BookWyrm-review-2026-11-30.tsv`; release build, node, public-route, journal, and rollback evidence is retained under `rebased-fbxl/.codex-deploy/uf-bookwyrm-347f0527-20261130T1320Z-fe/`.
