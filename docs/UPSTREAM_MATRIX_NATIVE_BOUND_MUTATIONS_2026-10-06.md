# Bound mutations and group collections

## Compared peer patches

- Misskey `6fe2252520e09fb15351c27cff2c18b32e6151d9`: escape chart array
  values correctly rather than concatenating unescaped PostgreSQL array literals.
- Misskey `b92a94eb9341f44ad68f5d2c73a489a322875319`: bind reaction values,
  poll indexes and IDs, buffered deltas and verified profile links.
- PieFed `a1b0061f1493b6ee5b0489037c328b7eea93cbbf`: refuse private/local-only
  community outbox, featured, replies and context export.

Complete fixed-SHA patches were inspected, including the buffered-reaction
hunk omitted from an initially truncated display. Primary identities are in
`native-136-comparison-evidence.json` in the continuity state directory.

## Native binding contracts

Native reactions, likes and poll option data are JSON values written through
Ecto changesets. Profile fields are arrays of maps; user string-array fields
use the PostgreSQL adapter's parameter encoding. Object identity predicates
bind actor/object IDs. The native statistics queries do not implement Misskey's
incremental chart array-concatenation code; their SQL is static, with ordinary
logging interpolation outside SQL. No hand-written SQL escaping helper was
introduced in place of native parameter binding.

The comparison exposed a separate native mutation-result defect:
`increase_quotes_count/1` and `decrease_quotes_count/1` expected an updated row
from `Repo.update_all/2` but omitted the query's selection. A successful update
therefore reported a false miss and did not refresh the object cache. Both now
select the mutated row, consistently with reply counters. The decrement also
uses the same explicit absent-value fallback while retaining a zero floor.

## Native collection contracts

The existing featured view already rechecks pinned objects and suppresses
private, local-only and deleted content. It was preserved, not rewritten or
recounted as a new repair. Existing outbox and context queries apply reader
visibility, and replies check visibility of their parent object.

Seven new group fixtures exercise outbox pages and cached totals, featured pins,
private replies and private context roots/pages. GET and HEAD deny anonymous
readers; context reads also deny an unrelated account. An addressed recipient
can still read the private collections. A locked Group actor continues to export
its genuinely public posts. Follow approval is not reinterpreted as privacy.

These fixtures assign authenticated local users using the existing ConnCase
convention. They prove controller/query permissions, not foreign HTTP signature
interoperability. No new whole-community private federation support is claimed
for stock PieFed communities that deliberately refuse federation.

## Scoped qualification

- All 21 required cases passed in two exact files: 14 bound-mutation/cache cases
  and seven group collection cases. No required skips or duplicate identities.
- Real PostgreSQL tests preserve apostrophes, commas, braces and backslashes in
  opaque IDs, likes, reactions, poll option JSON, user arrays and profile fields.
- Warning-as-error compilation passed; all three changed owners were formatted.
- The reused private database was stopped after qualification. The source/test
  transfer was 11,379 bytes; no complete source, dependency, build or database
  tree was copied and no production social action was performed.

## Remaining qualification

Full caller/authorization and signed-peer workflows, independent-connection and
cross-node cache races, malformed/overflowing historical aggregate values, full
release tests and types, dependency/vendor security, matrix tests, migrations,
rolling B-before-A deployment and every accessible page's ten-minute browser and
backend soak remain open. These focused checks are not a whole-codebase SQL or
collection security claim.

<!-- end of UPSTREAM_MATRIX_NATIVE_BOUND_MUTATIONS_2026-10-06.md -->
