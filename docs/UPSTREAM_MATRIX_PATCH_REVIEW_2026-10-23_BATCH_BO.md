# Current Matrix Patch Review, 2026-10-23, Batch BO

## Reconciliation

- Keep the 1,412-row legacy commit ledger separate from the 54-reference current-matrix branch review. Batch 13's 54 commits are a compare-window count, not 54 repository heads.
- The current-head baseline is `UPSTREAM_MATRIX_HEADS_20261023T023415Z_RESUME.csv`. The 16:12Z provider refresh found 11 advanced heads. Six already had exact-head dispositions in later receipts: Lemmy, Misskey, WordPress ActivityPub, Hollo, Forgejo, and Sharkey. Five advanced heads lacked exact-SHA dispositions and are reviewed below.
- Five branch heads were re-read at 16:25Z through official provider APIs: Discourse `c9d334e8b2ef730fa70fcbb880a16d79f4b5e7d2`, dokieli `fa240fc726a2c465ecdaa2636ecc614f8051e066`, Manyfold `9e38606863b8a01a26c3199613c33734aae0d266`, Mastodon `7bf5136e4e21a1f92ed65ec8c0853d0dbafdda2d`, and GoToSocial `4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7`.
- Exact-SHA search found review-note candidates for 49 of 54 snapshot rows before this batch. Excluding three identities not confirmed by a live provider response and three patch reviews still explicitly incomplete leaves 43 completed current-head dispositions. This batch closes the five remaining advanced heads it reviewed, bringing the reconciled inventory to 48/54. This is a current-head disposition count, not a lifetime unique-commit count.
- The canonical legacy audit status is 1,403 dispositioned / 9 open-revalidation / 1,412 total. This matrix batch changed no legacy rows.

## New current-head patches reviewed

### Discourse

- `130a4bf84d86bf89ac77129ff0f56e834ee8e1fb` permits `topic:1` in Discourse search. This is a Discourse search-filter boundary; no equivalent topic filter exists locally.
- `04db89f871be9176817c545e50744b9fc33f9236` sends workflow-variable imports as JSON and preserves nested type options. The BE's API clients already use JSON request bodies; the workflow editor/import endpoint has no local counterpart.
- `c9d334e8b2ef730fa70fcbb880a16d79f4b5e7d2` adds paginated JSON:API group relationships for the Data Explorer plugin. The plugin-only resource, permission model, and JSON:API framework do not map to Unfathomably's ActivityPub group collections or Pleroma/Mastodon API; no framework or endpoint was copied.

### dokieli

- `73a012c280e0562523dba160dfee8e535fec6e4c` changes document-detail display and slide typography in its slideshow stylesheet. There is no matching local slideshow/document-details view.
- `fa240fc726a2c465ecdaa2636ecc614f8051e066` reports Web Archive snapshot progress/results through action messages and safely handles rejected requests without a DOM event. Unfathomably has no Web Archive snapshot action to adopt this flow for.

### Manyfold

- `9e38606863b8a01a26c3199613c33734aae0d266` assigns priority 30 to Manyfold's FreeCAD embedded-thumbnail extractor. The local viewer has no FreeCAD archive extractor or competing thumbnail-handler registry, so a priority constant would have no effect.

### Mastodon

- `7bf5136e4e21a1f92ed65ec8c0853d0dbafdda2d` adds an admin Server Health page, scheduled checks, and ignore/restore controls. Its Rails/Sidekiq, Elasticsearch, and Mastodon update checks are not direct ports. Unfathomably already has health endpoints, Oban/search health workers, and HA critical alerts. A unified admin view could still help, but it must report both BE nodes, database role/replication, proxy failover, media synchronization, and protocol bridges instead of implying health from a single-node check. Defer this as a separately scoped operations feature.

### GoToSocial

- `4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7` keeps poll option `name` values as plain text rather than preformatted HTML. The current BE already normalizes harmless entities, rejects markup in poll labels, and exposes the validated string as the Mastodon option title. No local code change is needed.

## Other advanced heads carried forward

These exact current SHAs already have dispositions and were not counted again: Lemmy `92e077b5586edc9aa4659481cad334988162ece9`, Misskey `2dd2e114b72dc256bdfa0ce88a8387f5cf6bd348`, WordPress ActivityPub `7dc8a6d66f83b599f9e37922071c914a6c735509`, Hollo `55879f5beb58c7ce604b13e3897cf596f058f0ca`, Forgejo `1d9703c28a34dd8e35b37703cd4fa4d320da63d2`, and Sharkey `a60574a5a62cd797c43b14fdfd663066eb9e646e`.

## Remaining current matrix work

- Live branch identity is unconfirmed for FediGroups (Anubis challenge), Pleroma (official GitLab branch API returned 404), and microblog.pub (SourceHut returned HTTP 418). Saved SHAs are not treated as current.
- Iceshrimp JS and Vervis have resolved heads but patch content remains inaccessible. WAFRN's 248-file, 1,199,418-character merge remains unsliced and unreviewed.
- The prior Hollo-inspired semantic-markup subset is already in BE and FE source with changelog entries, but its focused regression test has not been run; it is implemented, not qualified.
- No product source, product changelog, test, build, lint, synchronization, or deployment changed in this batch. The five newest heads produced no safe direct product patch.

## Sources

- Discourse: https://github.com/discourse/discourse/compare/c28a253205e3324d21d3952303a9e44664400267...c9d334e8b2ef730fa70fcbb880a16d79f4b5e7d2.patch
- dokieli: https://github.com/linkeddata/dokieli/compare/74cedf2bca437f806175a708de3f2a00574e4295...fa240fc726a2c465ecdaa2636ecc614f8051e066.patch
- Manyfold: https://github.com/manyfold3d/manyfold/commit/9e38606863b8a01a26c3199613c33734aae0d266.patch
- Mastodon: https://github.com/mastodon/mastodon/commit/7bf5136e4e21a1f92ed65ec8c0853d0dbafdda2d.patch
- GoToSocial: https://codeberg.org/superseriousbusiness/gotosocial/commit/4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7.patch

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BO.md -->