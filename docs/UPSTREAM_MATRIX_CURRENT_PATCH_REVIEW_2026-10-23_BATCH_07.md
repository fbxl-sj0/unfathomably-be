# Current matrix patch review, Batch 07

Date: 2026-10-23

## Workstream separation

- Legacy Native API/UI ledger remains a separate task. The latest canonical
  resumption record reports 1,392 dispositioned and 20 open-revalidation rows
  out of 1,412. This batch does not edit or recount that ledger.
- Current matrix patch review is tracked independently by repository refs and
  exact commit SHA. The last saved inventory contains 54 refs; FediGroups is
  still not confirmed by a live provider API response.

## Manyfold browser compatibility data

- Reviewed Manyfold commit
  `bea4de3cae0edff2b3ff1f4075cafd69243c650f`, which advances Browserslist
  from 4.29.3 to 4.29.4 and refreshes its browser-version datasets.
- This behavior applies to Unfathomably FE because its lockfile contains
  Browserslist and the corresponding browser data dependencies used by the
  frontend build toolchain.
- Yarn 4.18.1 completed a recursive lockfile update. Its output reports
  baseline-browser-mapping 2.11.29, caniuse-lite 1.0.30001816,
  electron-to-chromium 1.5.458, node-releases 2.0.59, and
  update-browserslist-db 1.3.4 as the resolved changes. Browserslist itself
  did not appear among changed packages, so this command does not establish
  that its version changed.
- Registry-latest values queried before the update were not the same as the
  semver-compatible versions Yarn resolved; do not describe the resolved data
  packages as absolute registry latest.
- FE changelog records the browser-data refresh. No package manifest range was
  intentionally changed.
- The prior focused Unicode mention-boundary test passed 3/3 before this
  dependency refresh. No post-refresh test or build was run in this batch.

## Current-head refresh boundary

- A partial provider refresh found Discourse at
  `a64dc185f042d17b1786766856b5627376c1e806`; its combined search-filter
  change has no equivalent observer-order issue in Unfathomably FE.
- The other eight refs in that partial refresh were unchanged. This is not a
  fresh verification of all 54 refs and does not close current-head coverage.
- The prior BE Misskey URL-normalization implementation remains unqualified:
  the focused test could not compile dependency `majic` on this Windows host
  because `arpa/inet.h` is unavailable. No deployment was performed.

## Next actions

- Refresh the complete matrix inventory and reconcile exact heads before
  claiming current-head completion.
- Continue current-patch review independently from the 20 open legacy rows.
- Run FE qualification after lockfile refresh and qualify the BE candidate on
  a supported Linux runner; deploy only after the relevant release gates pass.
