# Federation matrix continuation, batch 66

## Canonical source reconciliation

- Owncast is audited from the canonical `owncast/owncast` project at the 0.3.0
  line. The 0.2.5 source is historical and is not a competing current copy.
  This closes the source-identity question; future Owncast work should refresh
  the canonical project, not alternate between those versions.
- Forgejo is sourced from `forgejo/forgejo` on Codeberg, Hubzilla core from
  `hubzilla/core` on Framagit, snac2 from `grunfink/snac2` on Codeberg, and
  Streams from `streams/streams` on Codeberg. Their GitHub aliases are not
  authoritative source locations.

## Patch dispositions

- Hubzilla core's October 1-19 branch window contains the group-root query
  revisions and icon parsing change reviewed here. The group-root revisions
  filter by thread-root state and remove an unnecessary ordering field; local
  group timelines already restrict results to discussion roots, so those
  query-specific changes are not copied.
- Hubzilla commit `a0f6f8a33ff5` accepts `icon` as either an object or an array,
  and reads `url` or `href` from the first array entry. The local actor parser
  already accepted a single Link object with `href` but did not unwrap the
  array form. Added array normalization that skips malformed entries and a
  regression case using an array-wrapped Link.
- Forgejo's October 19 two-factor redirect patch is already dispositioned in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_FORGEJO.md`; it changes Forgejo's
  browser login flow and has no equivalent local route to port. Do not count it
  as a new patch review.
- snac2's quote-own-post and poll-index fixes are already dispositioned in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_SNAC2.md`; equivalent local quote
  and poll behavior is covered. Do not count them again.
- Streams' canonical `release` head remains dated August 14, 2026, with its
  `dev` head dated August 23. No new October 1-19 commit was found; prior
  patch dispositions remain in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_STREAMS.md`.

## Accounting boundary

The matrix remains 52 mapped behavior lanes across 53 source rows, with the
hosted FediGroups lane kept distinct from verified source-repository lanes.
This batch adds a Hubzilla-derived repair but does not claim a new cumulative
matrix-head percentage or duplicate any previously reviewed Forgejo, snac2,
or Streams commits.

## Qualification

- The focused FE autocorrect test passed 1/1, and ESLint passed for its test file.
- `mix format --check-formatted` passed for the changed BE source and test.
- The focused BE test did not reach test execution: compiling native dependency `majic` failed because the Windows Erlang installation's `ei.h` was not resolved by the available C toolchain. No toolchain or dependency was installed or rebuilt.
- No BE or FE deployment was performed from this partially qualified batch.
- The earlier `0.25` Owncast reference was erroneous shorthand, not a separate canonical source. The canonical project remains `owncast/owncast` 0.3.0; 0.2.5 is a historical version.
