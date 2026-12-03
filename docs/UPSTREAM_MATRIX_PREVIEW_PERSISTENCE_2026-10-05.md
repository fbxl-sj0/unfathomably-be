# Preview persistence comparison

NeoDB `71321cc81b60af577007c378b148e9cd03744b3f` hardens its
Takahe preview model against remote text and dimension failures. The fixed
revision's model was inspected without cloning a repository. Native cards use
a JSONB metadata map, not the peer's bounded author/provider/image URL columns.
Their foreign column widths and tracking-parameter rewrites are not imported.

## Native repairs

- Validate decoded metadata at the card changeset boundary, not only the raw
  HTML body. Known display strings lose NUL; invalid UTF-8, unsupported JSON,
  invalid nested strings and unsafe identifiers fail before SQL.
- Preserve valid signed URLs exactly. Do not remove controls from URLs or
  truncate an identifier into another resource's address.
- Normalize optional pixel counts across common metadata aliases. Invalid or
  excessively long numeric values are omitted without discarding useful text.
  The supported ceiling is the PNG integer range, not a claimed native column
  limit. [PNG integer representation](https://www.w3.org/TR/png-3/#7Integers)
  defines the relevant range.
- Warm the committed card's cache before stream publication and use persisted,
  normalized fields for expiration work. Failed validation cannot replace a
  good persisted card; invalid previews cancel and negative-cache, while other
  failures remain ordinary retryable results.
- Accept whole-second and fractional Unix expiration values without raising;
  ignore malformed or out-of-range expiration data rather than interrupting
  valid preview delivery.

PostgreSQL JSONB rejects NUL even when a JSON encoder can produce its escape.
[PostgreSQL JSON types](https://www.postgresql.org/docs/18/datatype-json.html)
documents this storage distinction.

Pixelfed `c32642e686d1f6765bccb650d687d1c2b8a6a5c4` illustrates cache
publication after persistence. The concrete native preview order is repaired;
broader post-update transaction and place-cache comparisons remain open.
This does not claim global serialization of all preview writers or completion
of those unrelated cache owners.

## Qualification boundaries

Regression fixtures cover decoded metadata, actual JSONB storage, direct
changesets, identifier integrity, retained good cards, dimension forms,
cache-before-stream ordering, disabled streaming and retry classification.
The original implementations are retained as small file-level preimages for
two targeted baseline checks. Scoped test evidence is recorded separately.
Global qualification, HA deployment and browser soak remain pending.

<!-- end of UPSTREAM_MATRIX_PREVIEW_PERSISTENCE_2026-10-05.md -->
