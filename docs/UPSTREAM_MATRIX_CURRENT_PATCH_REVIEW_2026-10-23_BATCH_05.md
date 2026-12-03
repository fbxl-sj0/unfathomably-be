# Current matrix-head patch review, Batch 05

Date: 2026-10-23

## Queue separation

This receipt covers only new commits at the configured matrix heads. It does
not advance or close rows in the separate Native API/UI legacy ledger.

## Ref refresh and reconciliation

- Input inventory: UPSTREAM_MATRIX_HEADS_2026-10-23T014710Z_HTTP.csv, 54 refs.
- Provider APIs were refreshed against the captured branch refs. After
  correcting provider classification for git.friendi.ca and git.pleroma.social,
  and using the SourceHut v2 log page, 53 of 54 current heads were resolved.
- FediGroups at git.ondrovo.com remains unresolved: the API returned an Anubis
  anti-bot challenge instead of repository data. Do not treat its saved SHA as
  current until a readable ref is obtained.
- The first pass reported four API errors. Friendica addons and Pleroma resolved
  through their Forgejo APIs and matched their saved SHAs. microblog.pub's
  SourceHut v2 log page exposed the same saved SHA. Only FediGroups remains
  unresolved.
- Ten valid current-head hashes differed from the captured snapshot. Mastodon's
  new head is already covered by Batch 02. The XWiki snapshot value was
  malformed; the valid current SHA is already reviewed in the October 22
  current-head batch and Batch N. The remaining nine are new commit candidates.
- Exact patch diffs were reviewed for eight of those nine candidates. Forgejo's
  commit metadata and description were retrieved, but its exact patch diff
  remains pending. Codeberg returned rate limiting for the patch URL and its
  regular commit API route; the provider's git-commit API exposed the commit
  description.

## New candidate dispositions

| Project | Current head | Finding | Local disposition |
| --- | --- | --- | --- |
| Discourse | 23949cfdec87c246fa54c3830dd52f4f10d131ad | Bulk replacement of Ember truth-helper imports with built-in Ember truth keywords; removes an unused Ember dependency. | No equivalent dependency or template behavior in our FE/BE. No change. |
| dokieli | 74cedf2bca437f806175a708de3f2a00574e4295 | Adds annotation visibility and encryption menus, translations, and tests for dokieli's nanopublication workflow. | Encryption and access semantics are specific to nanopublications. No matching local annotation model. No change. |
| Forgejo | 1d9703c28a34dd8e35b37703cd4fa4d320da63d2 | Commit metadata says skipped final Action steps were omitted from completed-job log grouping because skipped status and timestamps were not handled. | Forgejo Actions runner/log aggregation is outside our application. Exact diff review remains open; no app change identified from the description. |
| Manyfold | 095a74bc72c5097a5bb6a155a079b889909325c7 | Bumps Browserslist and transitive browser-data packages in yarn.lock. | Dependency maintenance for Manyfold's frontend only. No local feature or behavior change. |
| Misskey | 2ef5eae959961f90f56fe9129e21a61a1c71f9e8 | Adds localized explanations for rejecting selection of sensitive media. | Locale-only change for a Misskey-specific blocked action. No corresponding local behavior was found. No change. |
| Sharkey | a60574a5a62cd797c43b14fdfd663066eb9e646e | Treats start-of-text like whitespace when inserting a mention, avoiding a leading blank before a mention in an empty composer. | Our Lexical autosuggest replaces the typed token in place and inserts trailing whitespace; it does not prepend a blank. No change. |
| WordPress ActivityPub | 7dc8a6d66f83b599f9e37922071c914a6c735509 | Makes reaction buttons inherit the host theme font. | Our status action control renders an icon and a design-system Text counter, not the WordPress block's text reaction button. No matching local defect identified. |
| Hollo | 55879f5beb58c7ce604b13e3897cf596f058f0ca | Adds ten opt-in Markdown extensions, bounded math/MathML handling, duplicate-footnote-ID handling, XSS tests, API/federation tests, and documentation. | Useful design evidence, but not a safe narrow port: syntax expansion changes HTML and peer interoperability, and math needs the full bounded parse/render/sanitize path. No change in this batch. |
| Loops | 0d2a881e459327ff5d551850ec55664e29717982 | Changes the FFmpeg build argument from 9.0.1 to 9.0.2 in Loops' container image. | Container-image pin for a different deployment; not an application-source change for our runtime. No change. |

## Already-covered heads and baseline correction

- Mastodon head aafbc4b6b64bf503d8178823d2b9f36f1f010e3f is already reviewed
  in UPSTREAM_MATRIX_CURRENT_PATCH_REVIEW_2026-10-23_BATCH_02.md. Do not count it
  again.
- XWiki current head 808ff9cc4af29b4e298eee8ee152da7c373e66f5 was already
  reviewed in UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_CURRENT_HEAD_BATCH_C.md
  and UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_N.md. The earlier snapshot
  value was not a valid 40-character SHA; this is a snapshot correction, not a
  newly advanced commit.
- No FE or BE product source change was justified by the eight fully reviewed
  diffs. No product changelog, tests, build, lint, synchronization, or
  deployment was performed in this batch.

## Open work

- Retrieve and patch-review Forgejo's exact diff for
  1d9703c28a34dd8e35b37703cd4fa4d320da63d2.
- Refresh the FediGroups head after its Anubis challenge can be passed through
  an available, approved browser surface.
- Continue the current matrix-head queue from the latest not-yet-reviewed
  commits. Keep this queue's counts separate from the 1,412-row legacy ledger.

## Source links

- Discourse: https://github.com/discourse/discourse/commit/23949cfdec87c246fa54c3830dd52f4f10d131ad.patch
- dokieli: https://github.com/linkeddata/dokieli/commit/74cedf2bca437f806175a708de3f2a00574e4295.patch
- Forgejo: https://codeberg.org/forgejo/forgejo/commit/1d9703c28a34dd8e35b37703cd4fa4d320da63d2
- Manyfold: https://github.com/manyfold3d/manyfold/commit/095a74bc72c5097a5bb6a155a079b889909325c7.patch
- Misskey: https://github.com/misskey-dev/misskey/commit/2ef5eae959961f90f56fe9129e21a61a1c71f9e8.patch
- Sharkey: https://activitypub.software/TransFem-org/Sharkey/-/commit/a60574a5a62cd797c43b14fdfd663066eb9e646e
- WordPress ActivityPub: https://github.com/Automattic/wordpress-activitypub/commit/7dc8a6d66f83b599f9e37922071c914a6c735509.patch
- Hollo: https://github.com/fedify-dev/hollo/commit/55879f5beb58c7ce604b13e3897cf596f058f0ca.patch
- Loops: https://github.com/joinloops/loops-server/commit/0d2a881e459327ff5d551850ec55664e29717982.patch

## Follow-up: exact Forgejo patch and full head-SHA join

- Retrieved Forgejo commit 1d9703c28a34dd8e35b37703cd4fa4d320da63d2 from its
  parent f36a03136c2579782020d03eb3d473a5535f12c4 through the provider Git API.
  The patch changes modules/actions/task_state.go and its regression test.
- The code now tracks the last done step separately from the last executed step.
  A skipped final step has no Stopped timestamp, so post-step logs use the last
  executed step as their time boundary. The test covers a successful step
  followed by a skipped last step and verifies post-step log placement.
- This is an Actions runner log-aggregation concern, not a direct match for
  Unfathomably's federation, Oban, or user-facing activity paths. No product
  change is warranted.
- A SHA join over 281 matrix review Markdown files found prior receipt coverage
  for the 44 already-covered resolved heads. The nine newly advanced, previously
  uncovered heads are reviewed in this batch. Mastodon's advanced head was
  already reviewed in Batch 02.
- The official FediGroups listing still shows the saved head prefix
  131a59b3b3 and a 2025-06-15 latest commit, matching the captured snapshot.
  This indexed page is not proof of a live 2026 head because the site's API
  still presents an Anubis challenge. Keep FediGroups provisional; current-head
  refresh coverage is 53/54 refs, not 54/54.
- All nine new candidates from this delta are now patch-reviewed. No FE or BE
  product source change, product changelog change, test, build, lint,
  synchronization, or deployment occurred.
