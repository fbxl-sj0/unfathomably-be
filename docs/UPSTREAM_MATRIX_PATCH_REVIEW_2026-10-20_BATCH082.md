# GoToSocial full-text search adaptation

## Upstream finding

GoToSocial commit `49d891062d746a17654f364b3b914b72bd393104` is titled
"enable FTS and much improved search on both SQLite and PostgreSQL". Its
published summary describes replacing concatenated-column `LIKE`/`ILIKE`
search with full-text search and adding SQLite FTS5 tokenizer tables. The exact
commit patch endpoint was unavailable during this pass, so this is an
adaptation of the confirmed search direction, not a line-by-line port.

## Local comparison and change

Unfathomably already uses PostgreSQL full-text search for status content and
content warnings, including `websearch_to_tsquery` on supported PostgreSQL
versions and a RUM-backed path when configured. However, matching results were
ordered by time (or the RUM recency distance), so a weaker match could precede
a stronger one.

The database backend now ranks matching documents with `ts_rank` using the
same vector and query as the matching predicate. Recency and activity ID are
stable tie-breakers. Empty-query/filter-only searches and existing visibility,
block, locality, media, and reply filters are unchanged. SQLite-specific FTS5
tables are not applicable to this PostgreSQL-only backend.

## Regression coverage and status

Added a focused database-search case proving that a repeated full-text match
ranks ahead of a newer weaker match. The test, formatting, compilation, and
runtime behavior were not executed in this pass. Frontend and live deployments
were not changed.
