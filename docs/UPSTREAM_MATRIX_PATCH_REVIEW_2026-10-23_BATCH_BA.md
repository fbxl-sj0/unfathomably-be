# Upstream patch review - Batch BA

Date: 2026-10-23
Scope: Hollo foreign-key index commit `52b4e6aa6c445355c76bdd9868a6eb634ee6e07a`.

## Source comparison

The exact upstream commit adds indexes for foreign-key cleanup. The read-only PostgreSQL writer audit recorded in the ledger found 69 of 70 foreign-key prefixes already covered. The missing prefix is `post_archive_imports.approved_by_id`; the table estimate was zero rows, so no current performance stall is claimed.

The native repair is `20261003173000_add_post_archive_approval_lookup_index.exs`. It uses concurrent index creation outside migration and migration locks, bounds DDL and checkout timeouts, verifies the index definition, retries an invalid concurrent build, and restores session settings. It refuses a wrong existing index rather than treating `IF NOT EXISTS` as proof of correctness.

| File | SHA256 |
| --- | --- |
| `priv/repo/migrations/20261003173000_add_post_archive_approval_lookup_index.exs` | `e118d94c2866c07d2d99bbbb8faff41a8b5ae680a3ad35f53c9fb6b4df7ac70f` |
| `test/pleroma/repo/concurrent_index_session_test.exs` | `eb54e9e765a036799a339f925c97962402cbeaf7b05721900930077d4831d118` |

## Qualification

Formatting passed. The focused migration-session suite passed 15/15 cases, covering bounded checkouts, valid-index detection, invalid-index retry, refusal of an unrelated definition, and session-setting restoration. It uses a bounded catalog double and does not run index DDL against the production schema.

The refreshed r4 capture archive SHA256 is `e4781b21629d50887f8511d2bc600f657edbacac5efb3146568888191e30cb62`; the selected shared group-cursor test remains at SHA256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`. The focused log SHA256 is `b3eb4b35c13cbaf43c6af3d7ccb6f0c551b5de2a80f5c9954516d9954bc2768a`. The receipt is `E:\codex-state\unfathomably-be-neodb-scoped-20261023T134733Z-r4\r4-index-qualification-receipt.json` with SHA256 `4d9216fc05b77430bce958fbe70ef6359c9acefa5dfdbf80be92ad7c895518c3`.

The runner used PostgreSQL 16, one CPU, Erlang/OTP 29.0.3, and Elixir/Mix 1.20.1; the project pins OTP 29.1.1. The exact row advances to scoped qualification with release pending. Live schema verification and HA migration rollout remain open.