# Upstream matrix continuation: 2026-10-22

## Implemented from a reviewed upstream behavior

Mastodon's attachment metadata handling treats original image dimensions as
independent of the optional aspect-ratio value. The FE shared helper now
derives a ratio from valid positive finite dimensions, falls back to a valid
aspect value, and otherwise returns no ratio. The video renderer now uses the
same helper as galleries, avoiding invalid `NaN` layout values when remote
metadata omits `aspect`.

Canonical FE files changed:

- `src/utils/attachment-aspect.ts`
- `src/components/status-media.tsx`
- `CHANGELOG.md`

This source change is not yet qualified. No FE tests or build were run in this
audit slice.

## Iceshrimp current-head reconciliation

The official `iceshrimp/iceshrimp` repository page reports release commit
`2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` (`v2026.5.5`, 2026-10-21), which
fixes a backend initialization typo. The preceding security release notes list
these behaviors: secure mode cannot be disabled; admin-account API tokens need
explicit admin access; moderator queue-dashboard access is restricted; a
moderator cannot reset another moderator's password; image input has both
dimension and megapixel limits; sign-in history omits request headers; and
private pages/clips do not emit crawler-visible metadata.

The Iceshrimp commit page, patch URL, and API commit endpoint redirect to the
Forgejo sign-in page in this environment. Public smart-HTTP ref advertisement
works, but no source patch was retrieved. The exact patch-level disposition is
therefore still open; release notes and commit subjects are not counted as a
patch review.

The local BE router evidence shows administrative APIs pass through
authentication and staff checks, with administrator-only scopes using
`UserIsAdminPlug`. Existing OAuth tests cover administrative scopes and reject
client-credentials issuance of admin scopes. This supports an equivalent
authorization boundary, but does not by itself prove equivalence to
Iceshrimp's explicit per-token admin-access opt-in. No security conclusion or
port is claimed until the exact patch is available and the remaining related
local paths are compared.

## Progress accounting

The prior saved current-head receipt was 49 of 50 repositories reviewed, with
Iceshrimp still open. The official Iceshrimp repository has since advanced to
the `v2026.5.5` release commit above, so the old numerator is not a current
completion percentage. Refresh and patch-review the current Iceshrimp head
before closing the lane. Keep current-head reviews, historical disposition
work, and code qualification as separate counts.

<!-- end of UPSTREAM_MATRIX_CONTINUATION_2026-10-22.md -->

## 2026-10-23 current-head continuation
- Reviewed Ibis commit 4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5 exactly; the
  change only relocates documentation and Markdown Guide links, so no runtime
  or FE port was justified. Recorded in
  UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_Q.md.
- Matrix audit remains active; this disposition does not close the matrix.