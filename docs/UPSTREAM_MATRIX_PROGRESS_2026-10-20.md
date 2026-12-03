# Upstream Matrix Backlog and Progress

Snapshot time: 2026-10-20 21:50 UTC

This report separates inventory, head freshness, commit review, and behavior
coverage. These counters overlap and must not be added into one completion
total. Owncast is excluded from the open queue as closed.

## Remaining work, quantified

- The behavior matrix has 52 lanes. The current ledger identifies 51
  source-backed projects; the historical coverage catalog has 52 verified
  repository rows, while FediGroups has a rejected source attribution and a
  behavior-only lane. Reconcile this one-project identity discrepancy by
  canonical source URL and lane ID before changing the denominator.
- Current-head freshness stood at 36 of 52 in the earlier snapshot. Six stale
  forge heads were refreshed in this pass: Iceshrimp JS, Iceshrimp.NET, PieFed,
  Streams, Mobilizon, and Sharkey. Provisional freshness is 42 of 52, with 10
  head refreshes left. A refreshed head is not a reviewed patch.
- The exact Mastodon rolling seven-day window from 2026-10-13 21:50:24 UTC to
  2026-10-20 21:50:24 UTC contains 110 commits. The prior audit snapshot records
  7 complete, 1 partial, and 95 untouched, or 103 rows. Reconcile the seven-row
  discrepancy by commit SHA; do not assume these are seven new commits or
  silently change the open count.
- The Mastodon 2025 history has 113 of 119 review rows open.
- The Native API/UI workflow audit has 206 stale open items.
- The cross-project commit corpus has 1,412 rows without a source-identity
  join. These are mapping work, not 1,412 confirmed code changes.
- PeerTube has 19 of 19 substantive compatibility reviews completed.

## Patch dispositions recorded in this pass

- Iceshrimp JS `feee759dc4e8b54c96917a82da654589f490c5cb` was patch-reviewed.
  It removes the configurable secure-mode switch and requires signed fetches
  globally, with private cache headers on ActivityPub documents. Do not port
  that global policy: it would prevent ordinary unsigned retrieval of public
  federation data. Unfathomably already has configurable strict/essential
  authorized-fetch modes and `private, no-store` on redacted actor responses.
- Mastodon `4c724894e4e3ca89d0ab0eb54edc97b95297654e` adds RFC 9421 ML-DSA-44
  verification. The matching verification and runtime-gated tests already
  exist in this BE source. Qualification remains open: the focused test never
  reached ExUnit because the Windows `make` path split this checkout's
  `E:\soapbox and rebased` path and generated repeated make warnings. The run
  was stopped; no test pass is claimed.
- Mastodon `17a3b279e49b1adc85c7fdce5855037943959069` consolidates several
  per-status existence checks. The local status renderer already preloads
  bookmarks and supports request-scoped relationship data, so no safe direct
  port was identified from this patch.
- Mastodon `f65db5bf245d7914f489f9af4336ef01d009f6f6` fixes home-timeline
  `since_id` and `min_id` forwarding. The local controller forwards the
  pagination params and its OpenAPI operation includes the shared pagination
  schema; no change was selected.
- Mastodon `f6c74a2a71c78627d8e8a1fc050968ce1e885a98` fixes account timeline
  visibility when excluding direct posts. Local account-status tests already
  cover keeping a followers-only post that mentions the viewer while excluding
  a direct post.
- Mastodon `9d7ab532917765467208d3dd9768fe2c70c9f4ea` narrows cursor filtering
  before an `any[]` hashtag join. Local tag pagination has dedicated
  `min_id` cursor logic; exact performance equivalence still needs a focused
  source/test comparison before closing this row.
- Mastodon `3c3a10047c24ca733409a5dc18dd1d998c574fdd` advances a pending-account
  notification resume cursor past the last processed account. No equivalent
  cursor-based pending-account notification scheduler was found in the local
  source search; no port was selected.
- Iceshrimp.NET `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9` visibly changes two
  localized strings to clarify that a client update is required. Its filtered
  Git retrieval also emitted `upload-pack: not our ref`; keep this patch receipt
  partial until the changed blobs can be retrieved without that error.

## Next bounded work

1. Reconcile the 52 behavior lanes against the 51 current source identities and
   resolve the seven-row Mastodon rolling-window mismatch by SHA.
2. Refresh the remaining 10 current heads, retaining per-repository receipts.
3. Continue the 95 untouched Mastodon seven-day rows and the 113 open Mastodon
   2025 rows in ascending difficulty, while separating the 206 Native API/UI
   items from commit review.
4. Repair the test invocation path without compiling through a directory name
   containing spaces, then qualify the existing ML-DSA test on a runtime that
   advertises ML-DSA-44 support.

<!-- end of UPSTREAM_MATRIX_PROGRESS_2026-10-20.md -->

## Matrix continuation 2026-10-20 (Iceshrimp.NET exact-head receipt)
- Reviewed Iceshrimp.NET `dev` head `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9` against its parent. The exact two-file patch only clarifies in English/French that a client update is required. No Unfathomably code port is warranted. The old partial-retrieval note is superseded. Full receipt: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_ICESHRIMP-DOTNET.md`.
- This closes one patch receipt only; it does not increment the unreconciled matrix-wide patch-review numerator. No BE/FE runtime source, changelog, tests, or deployment changed.

## Matrix continuation 2026-10-20 (Mastodon and PeerTube current heads)
- Refreshed official Git HEADs: Mastodon `2c540e458d6bb99ecb7729aec82078fc3dd2e175` (one-file Renovate scheduling/pinning configuration change); PeerTube `1e499b13d1ef16d1be2b2707b3e09f750764c43f` (104 client/server locale files only); Misskey remains at the already-recorded `8802b29c1336a29c39dfcdd98a1045b9bdef36e6` and was skipped. No BE/FE runtime port was indicated. PeerTube is a path-scope disposition because the filtered fetch omitted some translation blobs; no product behavior was involved.
- Full review receipt: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MASTODON_PEERTUBE_HEADS.md`. The last full freshness sweep remains 42/52; this targeted refresh does not establish which of the ten due lanes it advances. Overall patch-review numerator is still unreconciled.
