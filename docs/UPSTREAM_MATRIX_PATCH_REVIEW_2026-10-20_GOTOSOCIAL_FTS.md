# GoToSocial FTS commit review

Source: [GoToSocial search and FTS rewrite](https://codeberg.org/superseriousbusiness/gotosocial/commit/49d891062d746a17654f364b3b914b72bd393104)

The commit adds separate PostgreSQL GIN indexes for fields with distinct search
needs and keeps query expressions aligned with those indexes. It also adds
SQLite-specific tokenization and broader search arguments; those parts do not
map directly to this PostgreSQL-only runtime.

The local default GIN query searched `summary` and `content` as one
runtime-configured vector, while the existing object GIN index covered only
`content` with the fixed English dictionary. PostgreSQL could not use that
content index for the combined expression. The implementation now uses the
existing content index plus a concurrent partial summary index when the active
text-search configuration is English. Other configurations keep their prior
query path, and optional RUM search is unchanged.

Focused coverage was added for the index definition and summary-only search.
Backend qualification is pending: this Windows host cannot build the native
`majic` dependency because `arpa/inet.h` is unavailable. Run the focused test on
an existing Linux build host before deployment. The migration is additive and
concurrent; production query-plan benefit has not yet been measured.

## Supplemental search-semantics review

The same upstream commit also adds `before:` and `after:` time bounds,
account-field operators (`username:`, `domain:`, `note:`), and status-field
operators (`content:`, `content_warning:`). Unfathomably now supports the
field-scoped status operators. `content:` searches only the object body;
`content_warning:` searches only the ActivityPub summary. Conflicting field
scopes fail closed, and Meilisearch delegates scoped queries to PostgreSQL so
the constraint is applied before pagination. English searches retain the
field-specific GIN expressions; other configured text-search dictionaries use
an allowlisted JSON field name as a bound parameter, and scoped searches avoid
the combined-field RUM index.

## Final exact-commit disposition

- The `before:` and `after:` operators are not ported from this commit. The
  local Meilisearch document has an indexed Unix-time field, but malformed or
  missing ActivityPub `published` values deliberately fall back to the local
  object insertion time. Exposing that value as a strict publication-time
  filter would silently mislabel those posts. The PostgreSQL fallback stores
  the wire timestamp in JSON and has no verified indexed publication-time
  predicate or query-plan evidence; an unbounded cast/filter is not safe for
  the large production database.
- The `username:`, `domain:`, and `note:` account operators are also not ported
  by this commit. Account discovery combines ActivityPub, FASP, and Nostr
  candidates, ranks/caches candidate IDs, reapplies visibility, then paginates.
  Applying a new field filter after candidate ranking can omit valid results;
  a correct port requires a field-aware ranking and pagination contract.
- The SQLite tokenizer/schema and vendored FTS stack remain platform-specific.
  The local implementation already has indexed PostgreSQL full-text search,
  status filters, and body/content-warning field scoping. No safe additional
  product patch is selected from this exact GoToSocial commit. Its patch review
  is closed; date and account-field search remain separate product candidates,
  not unreviewed parts of this commit.
