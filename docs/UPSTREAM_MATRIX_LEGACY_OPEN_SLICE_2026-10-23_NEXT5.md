# Legacy Matrix Ledger: Next Five Open Rows

Date: 2026-10-23

Scope: the next five records, in CSV order, whose `Disposition` ends in
`_open`, after the five records in
`UPSTREAM_MATRIX_LEGACY_OPEN_SLICE_2026-10-23_FIRST5_f0036c220f5e.md`.
This is the historical ledger track only. It is not a current-head review.

Canonical ledger: `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`.

The ledger has 1,412 data rows and 23 `_open`-suffix rows. The rows below are
data-row numbers; their physical CSV line numbers are one greater because line
1 is the header.

## Exact row review

1. Data row 489: `mastodon/mastodon@8cf326a4233a819fb48949e899bd210acfc3ef92`
   (`Update dependency @formatjs/unplugin to v1.2.12 (#40660)`), current
   disposition `formatjs_transitive_owner_contract_stage3_open`.
   The [official commit diff](https://github.com/mastodon/mastodon/commit/8cf326a4233a819fb48949e899bd210acfc3ef92.diff)
   updates `@formatjs/unplugin` from 1.2.11 to 1.2.12 and its locked
   `@formatjs/icu-messageformat-parser` from 3.5.19 to 3.5.20 and
   `@formatjs/ts-transformer` from 4.4.21 to 4.4.22. The ledger's recorded
   primary-diff SHA-256 is
   `0f4fa536caff9e8c41c1f34699d0801752485783abe98fa19b3ffba33f499bdd`.
   These are build/message-format dependencies, not a federation protocol
   change. Preserve `_open`: the existing ledger evidence says the local graph
   does not use the unplugin directly but still has related parser/transformer
   ownership and compatibility questions. Needed to close: a current local
   lockfile/owner mapping for the parser and transformer, confirmation of the
   actual build path that consumes them, and a focused message-format/TypeScript
   build qualification or evidence that the affected packages are not used.

2. Data row 555: `kaihuri/mobilizon@1bf5107a027066fddb4117c60fd5850c643ae2fb`
   (`step backwards about upgrade of tz_world (regression to study) + remove
   picture ref in activitypub (timeout on no-existing media) - #2106`), current
   disposition
   `local_timezone_backend_qualified_media_fixture_assessment_open`.
   The [official commit](https://framagit.org/kaihuri/mobilizon/-/commit/1bf5107a027066fddb4117c60fd5850c643ae2fb)
   changes the `tz_world` requirement from `~> 2.3` to exact `2.3.0`, excludes
   `tz_world` from the dependency checker, downgrades the lock from 2.5.0 to
   2.3.0, and changes the Mastodon actor fixture's icon and header URLs to
   `null`. Its lockfile also contains unrelated dependency refreshes. The
   existing timezone assessment in
   `UPSTREAM_MATRIX_TIMEZONE_2026-10-02.md` documents why copying the timezone
   downgrade is not a substitute for qualifying the local backend/data setup;
   the separate fixture change is not covered by that timezone conclusion.
   Preserve `_open`: the upstream fixture establishes that Mobilizon tests a
   media-less actor, but does not establish the local import/render behavior or
   prove the timeout regression is resolved. Needed to close: a focused
   remote-actor fixture test with missing icon/header URLs that demonstrates
   successful profile import/render without a repeated failed media fetch, and
   the timezone dataset/backend evidence called for by the existing assessment.

3. Data row 556: `kaihuri/mobilizon@b00757c22341e829270de39673cc4df52e7b1c20`
   (`change timeout to download media`), current disposition
   `media_transport_budget_assessment_open`.
   The [official commit](https://framagit.org/kaihuri/mobilizon/-/commit/b00757c22341e829270de39673cc4df52e7b1c20)
   changes the remote-media client's receive timeout from 20 to 60 seconds,
   Tesla timeout middleware from 10 to 30 seconds, and adds up to five retries
   with a three-second delay. Preserve `_open`: this is a concrete policy
   change, but the patch alone does not show that its cumulative latency,
   worker budget, retry behavior, or repeated-download cost is safe for the
   local media pipeline. Needed to close: an explicit total-attempt time budget
   against the local job timeout, retry/idempotency and concurrency analysis,
   and bounded tests for slow responses, transient failures, and permanently
   missing media.

4. Data row 557: `kaihuri/mobilizon@121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a`
   (`update dependancies`), current disposition
   `dependency_security_qualification_open`.
   The [official commit](https://framagit.org/kaihuri/mobilizon/-/commit/121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a)
   refreshes BE lock entries including `h2` 0.12.0 to 0.12.3, `hackney`
   4.7.4 to 4.8.1, `hpax` 1.0.4 to 1.1.0, `mint` 1.10.0 to 1.10.1,
   `phoenix_template` 1.0.4 to 1.1.0, `quic` 1.8.2 to 2.0.1, `tz_world`
   2.3.0 to 2.5.0, and `webtransport` 0.4.5 to 0.4.7. It also raises
   `@sentry/vue` from major 10 to 11 and refreshes its JavaScript lockfile.
   Preserve `_open`: a dependency refresh is not by itself proof of either a
   security fix or a safe/equivalent change for this project. Needed to close:
   map each changed package to the local dependency graph and effective locked
   version, check authoritative advisories/release notes for the exact old and
   new versions, identify any security-relevant changes, and qualify any
   applicable API or major-version migration.

5. Data row 632: `rimu/pyfedi@4eea6189080caae82a4f5296cd490edbab8c823f`
   (`jpegxl`), current disposition
   `jpegxl_decoding_proxy_and_browser_contract_stage4_open`.
   The [official Codeberg commit](https://codeberg.org/rimu/pyfedi/commit/4eea6189080caae82a4f5296cd490edbab8c823f)
   changes three files: imports `pillow_jxl` in `app/activitypub/util.py`,
   adds `.jxl` to the common image-extension list in `app/utils.py`, and adds
   `pillow-jxl-plugin` to `requirements.txt`. This is decoder and upload/file
   classification work, not an ActivityPub wire-format change. Preserve
   `_open`: those edits do not prove the decoder is installed and usable in
   supported deployments, that remote JXL media is safely recognized and
   proxied, or that ordinary browsers receive a renderable preview. Needed to
   close: decoder availability/version evidence, MIME and file-sniffing checks,
   remote-media proxy and browser-fallback tests, plus valid and malformed JXL
   fixture results.

## Disposition result

No disposition is resolved by the evidence reviewed in this slice. All five
rows remain `_open`, and the canonical CSV is unchanged. The suffix-based open
count remains 23. This slice records the exact upstream patch behavior and the
additional evidence required to close each assessment without treating a
commit title, dependency bump, or upstream-only fixture as local qualification.

## Canonical reconciliation and continuation (2026-10-24)

- The searched path `lib/pleroma/http/activity_pub_document.ex` was misspelled.
  The canonical file is `lib/pleroma/http/activitypub_document.ex`; it already
  implements bounded ActivityPub document discovery from Link/HTML alternates
  and content negotiation. It is not an inbound integrity-proof verifier, so
  no missing proof-verification module was found at this path.
- The current canonical CSV remains authoritative. Its current dispositions
  for these five commits are:
  - Mastodon FormatJS row 489: `native_formatjs_icu_parser_resolution_3_5_21_implemented_release_pending`.
  - Mobilizon timezone/media-fixture row 555:
    `local_timezone_backend_qualified_media_fixture_assessment_open`.
  - Mobilizon media-timeout row 556: `media_transport_budget_assessment_open`.
  - Mobilizon dependency row 557:
    `native_peer_dependency_owner_current_equal_or_newer_security_advisory_reviewed_no_port_closed`.
  - PyFedi JPEG XL row 632:
    `native_jpegxl_remote_preview_current_source_scoped_qualified_release_pending`.
- The dependency row is already reconciled locally: the BE lock has h2 0.12.4,
  hpax 1.1.0, mint 1.11.0, phoenix_template 1.1.0, quic 2.1.1, tz_world
  2.5.0, and webtransport 0.4.8; the vendored Hackney source is 4.8.5 with
  project patches. The FE does not own `@sentry/vue`. No dependency bump from
  this Mobilizon commit should be copied.
- The missing-image behavior has an existing safe rendering contract:
  `user_view_test.exs` verifies that a user without an avatar emits neither
  `icon` nor `image`. This does not yet prove the complete remote actor import
  path or its media-fetch side effects, so row 555 remains open pending that
  focused fixture qualification. The unrelated tz_world downgrade remains
  rejected in favor of the already-qualified local dataset.
- Do not port Mobilizon's overlapping 30/60-second timeout and retry policy as
  a global default. Local HTTP defaults are 5 seconds, while media preview work
  is normally bounded to 2 seconds and capped at 10 seconds. Row 556 remains
  open until a concrete slow-media failure justifies a per-operation budget
  and bounded retry/worker-timeout tests establish a safe total ceiling.
- This reconciliation changed no CSV dispositions. Rows 489, 557, and 632
  retain their current release/closed states; rows 555 and 556 remain the two
  unresolved items from this five-row slice. No BE source or production node
  changed in this reconciliation.

## Current CSV reconciliation (2026-10-24)

- The canonical CSV has since advanced Mobilizon row 555 to
  `tz_world_update_backend_alignment_fixed`. The earlier row-555 disposition
  above records the state at that reconciliation and is superseded by the
  current CSV.
- The current actor-import test in
  `test/pleroma/web/activity_pub/activity_pub_test.exs` uses null `icon` and
  `image`, asserts successful import with nil avatar/banner, and only mocks the
  actor-document request. An unexpected media request therefore fails the
  test. This source evidence supports the CSV's media-less-actor disposition;
  the test was not run in this pass.
- The current CSV already closes Mobilizon row 556 as
  `no_port_remote_media_proxy_architecture`. Its dedicated downloader timeout
  and retry policy does not map to the local media-proxy architecture; no
  runtime change was made for this row.
- The sole current explicit-open row is Pixelfed's BlockSyncService inbox
  integration. Its remaining private block-sync endpoint and runtime
  qualification are a separate current-patch assessment.
