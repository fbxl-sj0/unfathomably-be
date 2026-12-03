# Upstream matrix patch review: snac2, Mobilizon, and Mastodon

Date: 2026-10-20

This batch records source-level dispositions, not a reduction to the historical
1,412-row ledger. That ledger still needs full-SHA reconciliation, and the
Mastodon weekly counts below remain the last reconciled snapshot until newly
reviewed commits are joined to it.

## snac2

Reviewed the five substantive source commits in the current October 17 window:

- `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e`: self-quoting via `RE:` is already
  supported through `quote_id`; the quiet-quote regression test covers it.
- `49c0e102337bf18c79c152ad20902586ab4005b9`: the `fseek()` argument correction
  is specific to snac2's C storage layer and has no equivalent local call site.
- `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3`: poll choices are parsed as
  integers or fully consumed decimal strings, then range-checked locally.
- `eada63b66f00a376424c2ff55918e028d5c870ec`: filesystem token cleanup does not
  map to our database-backed OAuth model; existing janitors prune expired
  tokens and stale authorization grants.
- `8c0e4bc69c0481e838e0d8bf515445ff30fa6093`: snac2's private RSS-file cache
  change has no matching on-disk cache route in this backend.

No source port was justified by this window.

## Mobilizon

Reviewed the five commits through current head
`f2590486f6ee056f01fa05412a16f9a08c65357e`:

- `f2590486f6ee056f01fa05412a16f9a08c65357e` is release and dependency
  snapshot work.
- `1bf5107a027066fddb4117c60fd5850c643ae2fb` pins a timezone dependency while
  investigating a regression and adds null actor-image fixtures. Local actor
  image normalization already treats null or malformed URLs as absent.
- `b00757c22341e829270de39673cc4df52e7b1c20` adds retries to a media-download
  architecture. Unfathomably proxies remote media through bounded HTTP pools
  and has a failed-image fallback; copying the download retry loop would add
  work without addressing the same failure path.
- `121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a` changes dependency lockfiles.
- `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4` preserves a Mobilizon migration
  column while removing obsolete TODO tables; there is no corresponding local
  workflow.

No source port was justified by this window.

## Mastodon current head and focused follow-up

The eight-commit October 19-20 head screen found no uncovered defect suitable
for a direct port. Relevant behaviors are already present locally:

- `ee95264639c2`: non-empty status results render in
  `src/features/compose/components/search-results.tsx`; its focused test asserts
  that a returned post is visible.
- `c9f4bb23ea52`: composer draft recovery already registers a `beforeunload`
  warning when a draft would be lost.
- `8ca3605db0e8`: notifications render through the shared Status component,
  which includes the quote-aware status renderer.
- `5204e8ab940f`: nullable attachment metadata is normalized and accessed
  safely by the local attachment path.
- `0d10e7b3d956`: Safari IME composition handling is already present.
- `2edbd803e2fd`: confirmation mail already includes the action link for
  application-created accounts.
- `77f42b61dbdc`: vertical Mongolian text support is already represented in the
  local status rendering and styles.
- `270be0b99a01`, `684b0f574c85`, `f40067d31b07`, and `16524aaba202` are
  translation, admin-only localization, or visual redesign changes without a
  demonstrated backend/federation defect to port.

Additional exact patches inspected in the October 19 feed included the
display-name weight, card-author wrapping, quick-boost shortcut, server theme
color, and confirmation redirect changes. They are not counted as completed
matrix dispositions until their local counterparts are explicitly reconciled.

## Queue accounting

- Matrix scope: 52 behavior lanes, consisting of 51 source-backed repositories
  and one behavior-only lane.
- Current-head mapping: 50 concrete lookup results; microblog.pub's SourceHut
  source mapping remains unresolved. This is a source-discovery count, not a
  patch-review count.
- Mastodon, 2026-10-13 through 2026-10-20: last reconciled snapshot is 7 fully
  reviewed, 1 partial, and 95 untouched out of 103. Do not subtract this
  batch's SHAs until joined against the weekly receipt list.
- Mastodon 2025 screen: 6 patch-reviewed and 113 open out of 119 screened.
- Cross-project 2026-09-22 through 2026-09-30: 1,412 rows across 33 streams;
  the unique open-SHA count is not yet computed.
- PeerTube seven-day slice: 19 substantive commits dispositioned; 13
  translation-only rows were screened separately.
- Hubzilla October 13-20: 8 of 9 code/configuration diffs reviewed; the
  URL-encoding diff remains inaccessible through the recorded official routes.
- The 206-entry API/UI inventory is stale and unvalidated. It is not a count
  of confirmed defects.

No tests, builds, or deployments were run for this source review.
