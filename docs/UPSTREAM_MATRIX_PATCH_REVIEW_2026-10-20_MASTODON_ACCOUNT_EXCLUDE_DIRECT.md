# Mastodon account timeline `exclude_direct` review

Date: 2026-10-20

## Upstream patch

- Repository: `mastodon/mastodon`
- Commit: `f6c74a2a71c78627d8e8a1fc050968ce1e885a98`
- Upstream file: `app/lib/account_statuses_filter.rb`
- Finding: `exclude_direct` must remove direct messages without removing
  followers-only statuses that the requester is authorized to see, including
  a private post addressed to the requester.

## Unfathomably disposition

The account status API did not advertise or normalize Mastodon's
`exclude_direct` parameter. Its existing `exclude_visibilities[]=direct`
filter already applies the correct visibility-aware query. The controller now
maps the boolean alias to that existing filter, unions it with any explicit
visibility exclusions, and leaves visibility authorization in the existing
ActivityPub query path. Regression coverage exercises both `true` and `1` and
asserts the existing followers-only-mention result remains visible.

## Related Mastodon commits checked

- `77f42b61dbdc35b9ed4c621f4b729202fddca6ed` was already recorded and tested
  for Mongolian vertical layout; it is not counted again here.
- `4163e0aa0a3a66b0a2e93c0a339325067816cad8` changes the advanced-layout
  composer trigger stacking. Unfathomably routes composition through its
  shared modal root instead of that trigger surface, so no equivalent patch
  was justified.

## Workload counts as of 2026-10-20 22:58 UTC

- Federation matrix: 52 behavior lanes, comprising 51 source-backed lanes and
  one behavior-only FediGroups lane. The checkpoint records current heads for
  all 51 source-backed lanes; the exact joined patch-review numerator remains
  unreconciled.
- Historical corpus: 1,412 unique repository/SHA rows across 33 streams. The
  partial SHA receipt index joins 8 rows; the other 1,404 are unmatched to that
  index, not proven unreviewed.
- Mastodon current window, 2026-10-13 00:00 through 2026-10-21 00:00 UTC:
  GitHub returned 122 commits. The older receipt has 103 rows, a 19-row count
  delta. The exact SHA intersection and unmatched count still need joining;
  19 is not asserted to be the number of missing commits.
- Mastodon 2025 snapshot: 113 of 119 candidates were marked open; that queue
  needs exact-SHA revalidation.
- Native API/UI snapshot: 206 stale candidates need revalidation.

These are separate, overlapping inventories and must not be summed into one
backlog total. Owncast remains closed and was not rechecked.
