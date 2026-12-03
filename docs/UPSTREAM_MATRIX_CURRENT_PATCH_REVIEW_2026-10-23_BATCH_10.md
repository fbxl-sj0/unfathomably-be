# Current matrix-head patch review, 2026-10-23, Batch 10

This batch continues the current-head patch lane. It is distinct from the
legacy API/UI ledger. The exact-SHA join against the saved 46-commit current
head delta remains pending; this review therefore does not decrement the
global unreceipted count.

## Deduplication correction

- Discourse `995c593aba14acad5a39b1ae84623b6283689cbf` was already reviewed in
  the pre-existing current-head pass. It fixes stale class-level memoization
  for Discourse custom moderation flags and MessageBus updates. It is not a new
  disposition in this batch and must not be counted again.

## Reviewed patch

### dokieli annotation visibility and encryption menus

- Commit: `74cedf2bca437f806175a708de3f2a00574e4295`
- Primary patch: <https://github.com/dokieli/dokieli/commit/74cedf2bca437f806175a708de3f2a00574e4295.patch>
- The editor replaces icon-only toggles with explicit visibility and
  encryption menus, explanatory option descriptions, accessible summaries,
  and tests for the visibility menu.
- Disposition: no direct port selected. dokieli's annotation ACL and
  client-side encryption apply to Web Annotation/nanopublication storage; they
  are not equivalent to ActivityPub `to`/`cc` visibility or encrypted
  ActivityPub delivery. Reusing those labels without the same key and storage
  guarantees could misrepresent privacy. The menu's explicit, explanatory
  choice pattern is a UI lesson only, not evidence of missing federation
  behavior.

## Qualification and deployment

- No product source or changelog was changed in this batch.
- No tests, build, or deployment were run; the dispositions are protocol and
  architecture boundaries, not proposed code changes.
- Continue the saved current-head SHA delta and join each reviewed full SHA to
  the receipt set before updating the remaining-work count. Keep the legacy
  ledger tally separate.
