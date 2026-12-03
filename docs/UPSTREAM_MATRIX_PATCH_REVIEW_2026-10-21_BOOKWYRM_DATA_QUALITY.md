# BookWyrm data-quality patch review: 2026-10-21

## Reviewed patch

- BookWyrm PR #4194, merged as `3c92253d7fba4537f56529171d1f980594de0eac`, adds an administrator-facing report for malformed ISBN lengths and lets an administrator block automatic merging for affected editions already marked as duplicates.
- The reported failure is that imported records can contain an ISBN-13 in an ISBN-10 field, or otherwise garbled ISBNs, and duplicate detection can then produce false positives. BookWyrm retains the source values so they can be corrected instead of silently discarding imported metadata.
- The patch also separates duplicate-data management from the broader data-problems view. Its report limits displayed examples and avoids offering a merge-blocking action where no affected duplicate records exist.

## Unfathomably evidence and disposition

- The native discovery migrations index `isbn10` and `isbn13` separately from object JSON, with each indexed value bounded to 64 characters. This establishes that both identifiers participate in local book discovery; it does not establish that malformed identifiers can trigger an automatic merge.
- Do not copy BookWyrm's database constraint suggestion or drop malformed imported values. Remote catalogue data may be repairable, and destructive normalization could lose the original identifier needed for that repair.
- The local catalogue is keyed by ActivityPub object identity, and shelf entries retain a book URI; no automatic ISBN-based merge path was found. `BookCatalogue` explicitly does not merge remote catalogues. The read-only `DataQuality` report normalizes valid ISBN-10/ISBN-13 values only for same-reader duplicate candidates and omits malformed values from those candidates.
- Existing tests cover a checksummed ISBN-13 placed in an ISBN-10 slot, the inverse mismatch, invalid checksums, equivalent valid ISBN-10/ISBN-13 values, and the fact that duplicate candidates do not merge editions. The source and test assertions were inspected but not executed in this pass.
- Disposition: already covered for this product's data model; no source change is warranted. BookWyrm's merge-blocking admin action addresses an automatic ISBN-driven merge path that Unfathomably does not have. This closes this exact PR review only, not the BookWyrm lane or a current-head receipt join.

## References

- https://github.com/bookwyrm-social/bookwyrm/pull/4194
- https://github.com/bookwyrm-social/bookwyrm/commit/3c92253d7fba4537f56529171d1f980594de0eac
- `priv/repo/migrations/20260725214500_add_book_identity_discovery_index.exs`

