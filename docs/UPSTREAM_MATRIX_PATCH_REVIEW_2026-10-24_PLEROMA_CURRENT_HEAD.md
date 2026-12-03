# Pleroma current-head review: legacy PostgreSQL sequences

Date reviewed: 2026-10-24

## Upstream finding

- Develop head: 256c493ec6935ccc9994d4c3b1126cba779bce12, merged 2026-10-22.
- Change: remove the obsolete activities_id_seq, chats_id_seq, and users_id_seq sequences after their tables moved to Flake IDs.
- Original change: 9921e802c9b0e76c9d0f3f8021bfd7df1da30b15.
- Official review: [Pleroma PR #7969](https://git.pleroma.social/pleroma/pleroma/pulls/7969).

## Local disposition

Already integrated in priv/repo/migrations/20261023030000_delete_legacy_id_sequences.exs. The local migration drops only those names, uses IF EXISTS, and explicitly recreates the names on rollback. Its regression tests cover pre-existing and already-absent sequences, assert that ID column defaults remain unchanged, and check rollback recreation.

No source change is needed. The local implementation is more defensive and reversible than the upstream migration. Tests were not rerun during this review. This review does not claim a new CSV row/hash join or alter the CSV's pending PieFed gallery entry.