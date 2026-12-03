# Native hashtag pruning and post association

This is a persistence follow-up to the canonical identity and lock-order
comparison in native batch 138. It does not close that comparison's signed-peer,
full matrix or release qualification requirements.

## Transaction boundary

Batch hashtag insertion deliberately uses `ON CONFLICT DO NOTHING`, avoiding
updates to heavily used existing tags. Resolved rows now take `FOR KEY SHARE`
in ascending ID order, matching the janitor's `FOR UPDATE` order. The outer
post transaction holds these locks until its many-to-many links are committed.
The janitor then checks references in a fresh READ COMMITTED statement.

If pruning deletes an existing conflicting row before lookup obtains its lock,
lookup recreates the missing names and retries once. A repeatedly disappearing
name returns an error rather than a successful but incomplete tag list.

Object creation, including idless objects, keeps tag resolution and post/link
insertion in one transaction. An object insertion error rolls back new tags.
Direct callers preparing a changeset and writing its associations must likewise
keep preparation and insertion inside one transaction; a standalone tag lookup
does not promise a permanent lease after its transaction ends.

## Qualification boundary

Nine focused cases cover independent pruning/association transactions, a
pruner-first lookup, unchanged hot-row identity, stable lock ordering, shared
transaction IDs, forced insertion failure, parent rollback and useful cleanup.
Four are also run against the preceding runtime to check regression sensitivity.
Results are recorded separately; this document alone is not evidence of a pass.

Global worker contention, signed peer ingestion, consolidated suites, strict
release lint, deployment and authenticated/anonymous browser soaks remain
required. No production fixtures are created and the existing isolated build
and PostgreSQL cluster are reused.

<!-- end of UPSTREAM_MATRIX_NATIVE_TAG_PRUNING_2026-10-07.md -->
