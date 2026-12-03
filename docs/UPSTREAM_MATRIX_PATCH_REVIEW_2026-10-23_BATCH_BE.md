# Upstream patch review - Batch BE

Date: 2026-10-23
Scope: Pleroma merge commit `256c493ec6935ccc9994d4c3b1126cba779bce12`,
including commit `9921e802c9b0e76c9d0f3f8021bfd7df1da30b15`.

## Upstream behavior

Pleroma removes the obsolete PostgreSQL sequences `activities_id_seq`,
`chats_id_seq`, and `users_id_seq`, whose tables had been converted to Flake
IDs. The migration uses `DROP SEQUENCE IF EXISTS`; its changelog fragment names
the three converted tables. The PR explains these sequences are never assigned
values after conversion. The upstream change is a small schema cleanup, not a
table-data or database-size reclamation operation.

Sources: [merged PR #7969](https://git.pleroma.social/pleroma/pleroma/pulls/7969),
[changed files](https://git.pleroma.social/pleroma/pleroma/pulls/7969/files).

## Local comparison

This behavior was already implemented in
`priv/repo/migrations/20261023030000_delete_legacy_id_sequences.exs`. The local
migration has explicit `up/0` and `down/0`; rollback recreates the three
sequence names. The dedicated test
`test/pleroma/repo/migrations/delete_legacy_id_sequences_test.exs` covers
dropping them, tolerating absent sequences, preserving current ID defaults,
and recreating the names on rollback. Both `CHANGELOG.md` and `changelog.txt`
already record the change.

Disposition: already implemented; no additional source or changelog edit is
warranted. The local migration is more rollback-explicit than the upstream
`change/0` implementation.

## Qualification

The local migration test was not run during this review. The upstream PR page
records passing unit-test, lint, and changelog checks, but those are not local
qualification evidence. The saved full Pleroma head SHA matches the current
official page's displayed prefix. No deployment or live database migration was
performed.
