# Upstream matrix patch review, 2026-10-20 batch 083

## GoToSocial search overhaul

- Reviewed GoToSocial commit `49d891062d746a17654f364b3b914b72bd393104`
  (`enable FTS and much improved search on both SQLite and PostgreSQL`).
- The database/index redesign is not a direct port: it changes GoToSocial's
  storage/query abstraction for SQLite and PostgreSQL, while Unfathomably has
  separate Meilisearch and PostgreSQL search backends.
- The useful status-query contract is partly present here already: reply and
  sensitivity predicates, local/remote status filtering, media/poll predicates,
  and image/video/audio predicates. Quoted filter-like text is kept literal.
- The OpenAPI descriptions omitted locality and media-type predicates even
  though the parser/backend already support them. Both search API versions now
  document the actual supported tokens, and regression coverage records the
  token and quoting contract.
- Still a partial semantic match, not a closed GoToSocial port. Free-text
  `from:`, `before:`/`after:`, `content:`/`content_warning:`, and
  `relation:following`/`relation:followers` need separate design because they
  require author/date/CW indexing or relationship-aware filtering before
  pagination. Do not count the existing `account_id` and `following` request
  parameters as equivalent query operators.

## Queue accounting

- The 52-lane matrix has 51 source-backed lanes; 50 have a current-head source
  mapping and one SourceHut lane remains unverified.
- The 1,412-row historical ledger still has no settled deduplicated denominator;
  its row count is not a count of open work.
- Separate queues remain separate: API/UI ledger 1,206/1,412 dispositioned;
  Mastodon weekly window 12/103 closed, 1 partial, 90 untouched; Mastodon 2025
  window 6/119 patch-reviewed, 113 open.
- This batch adds no closed historical rows and does not claim the GoToSocial
  search overhaul fully implemented. The API/UI omission and regression contract
  are repaired; four classes of search semantics remain explicitly partial.

## Continuation correction: relation operators

The remaining-semantics note above predates batch 70. The BE now implements
`relation:following` and `relation:followers` as accepted-follow database
subqueries, with Meilisearch requests delegated to PostgreSQL and both search
API descriptions updated. The older 51-source denominator is also superseded
by the 52-mapped-source reconciliation recorded in batch 70. Date and
content-warning operators remain separate review candidates.
