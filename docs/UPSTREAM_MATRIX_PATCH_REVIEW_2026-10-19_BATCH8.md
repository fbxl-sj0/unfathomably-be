# Upstream matrix patch review, 2026-10-19 batch 8

This is an append-only review slice. Commit identities are stable; repeated
commits from earlier matrix notes are not counted as new coverage.

## Ibis

- Current head observed: `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5`
  (documentation move, 2026-10-16). The recent dependency refresh is
  `5b30f12b3fc8a883c464ef9bfc58f049582fb2fd` (2026-10-01).
- Patch reviewed: `6d6ab733cad483053aa460bc20a5ad949ad90f3e` converts
  punycode host labels to Unicode for human-readable article-domain display.
  Unfathomably already uses IDNA encoding for resolution and handle search.
  Do not change account identity display to Unicode without a deliberate
  homograph/confusable policy; the patch is not a protocol interoperability
  fix and is not transplanted.
- Patch reviewed: `3eca3f25c7b272101c1a8fa8df8151034fa012bd` permits
  parentheses in Ibis article titles. Ibis validates its wiki-specific title
  field; this is not evidence of an equivalent restriction in Unfathomably's
  generic status/title path, so no code change is justified.

## Castling.club

- Current head observed: `9425d14be5c78941fbb4d5efecda6ee4dff34eb9`
  (dependency upgrade merge, 2026-06-09).
- The 2026 history visible at the head is dependency/toolchain maintenance
  (including JSON-LD and test framework upgrades), not a chess federation
  behavior change. No patch is transplanted from this slice.

## Iceshrimp

- Iceshrimp.JS current head observed:
  `feee759dc4e8b54c96917a82da654589f490c5cb` ("Always enforce secureMode",
  2026-10-18). The public Forgejo page and its API redirect to sign-in in this
  environment, so the commit diff was not available. This is a head refresh,
  not a patch review; do not infer or implement behavior from the title alone.
- Iceshrimp.NET current head observed:
  `c1b96a7618` (storage prefix compatibility for instances migrated from
  Iceshrimp-JS, shown on the project repository page). The commit description
  says migrated `accessKey` values may already include the object-storage
  prefix, while the .NET backend adds it again, causing media 404s. Our S3
  adapter tests already exercise bucket paths and configured namespaces, but
  the upstream diff was not accessible for an exact algorithm comparison.
  No source change is justified without a failing Unfathomably fixture or
  reproduction of the same stored-key layout.

## Batch disposition

- Exact patch reviews in this slice: two Ibis commits.
- Additional current-head dispositions: Castling.club and both Iceshrimp
  implementations; the Iceshrimp.JS diff remains inaccessible.
- New source changes: none.
- Existing Gancio Place validator change remains unqualified. The focused Mix
  test did not reach assertions because the Windows dependency toolchain lacks
  the required POSIX headers; it has not been deployed.
- No production systems, migration guardians, supervisors, or timers were
  changed.
- Matrix-wide completion totals remain unreconciled; do not derive a new
  percentage from this slice.
