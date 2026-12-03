# GoToSocial search operator adaptation - 2026-10-20

## Upstream evidence

- GoToSocial search commit: `49d891062d746a17654f364b3b914b72bd393104`
  (`enable FTS and much improved search on both SQLite and PostgreSQL`, 2026-10-14).
- Current mapped upstream head observed through the official Codeberg API:
  `d02dc1533a89aa71aed9235ececfc6676795693f` (2026-10-19).
- The official GoToSocial search guide documents `from:username` and
  `from:username@domain` as status-author filters.

## Local disposition and implementation

Unfathomably already has quoted boolean/media search operators and separate
PostgreSQL and Meilisearch backends. Replacing those with GoToSocial's FTS5 or
PostgreSQL-specific indexing architecture would be a large, unnecessary port.
The useful cross-platform behavior is author-scoped search.

The BE now parses a bounded `from:` handle, resolves it only through the local
user table, and applies the author restriction before pagination. Unknown
handles deliberately return no results; the search path does not trigger
WebFinger or remote actor fetching. Meilisearch delegates this filter to the
database backend because author identity is not part of its current index.
Repeated distinct `from:` values are rejected as an empty result rather than
silently broadening or choosing an arbitrary author.

## Qualification state

- Added parser and database-search regression coverage for local handles,
  remote-handle syntax, and unknown identities.
- Added an explicit database-search regression assertion that two distinct
  `from:` operators return no results instead of broadening the author filter
  or selecting one author arbitrarily. This pins existing behavior; it changes
  no runtime code.
- Focused backend qualification remains pending. A temporary drive mapping and
  process-local Git utility PATH bypassed the `uname` and workspace-space
  issues, but Windows then failed to compile `majic` because its native helper
  requires POSIX `arpa/inet.h`. WSL is not installed. No dependencies or
  machine-wide PATH settings were changed; do not claim the backend test passed.
- The remaining GotoSocial search operators and search-index architecture were
  not ported; this receipt closes only the author-filter behavior candidate.
