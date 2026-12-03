# Upstream patch review - Batch AM

Date: 2026-10-23
Scope: NeoDB candidates 61cc6d7 and ab72b65 from the 2026-10-01 ledger window.

## Candidate 61cc6d7

Upstream commit: https://github.com/neodb-social/neodb/commit/61cc6d7169f2b698fc7fb53b9e9a67ca796a5fc1
Primary diff SHA256: 89344d987c79301e04e4585e21fd805ffb045e6f7ca8a2c0774eb77248464633

The native app and remote actor owners already enforce the actual OAuth and user column bounds. Rich media previews and mention tags are JSONB-backed; the native code keeps valid long preview URLs intact and does not need NeoDB's varchar limits. The remaining native risks were btree-indexed actor/reply references and terminal handling for PostgreSQL data exceptions.

The current implementation adds 2,048-byte text checks for indexed ActivityPub `actor`, `attributedTo`, and `inReplyTo` fields, including nested activity reply targets. Conflicting atom/string keys for IDs and indexed references are rejected. `ReceiverWorker` now cancels returned and raised PostgreSQL SQLSTATE class 22 errors with only SQLSTATE and job ID in the warning; existing serialization failures remain retryable or are re-raised when raised.

## Candidate ab72b65

Upstream commit: https://github.com/neodb-social/neodb/commit/ab72b6521070f9c73c92f2002ddf3996937f217e
Primary diff SHA256: d9fe386944e95ad0756b32de54a3787a323beab11ae6e79058386bf7c043de7f

Native decoded ActivityPub storage rejects NUL and invalid UTF-8, limits traversal depth, and preserves authenticated bytes rather than normalizing them. Native book shelf presentation fields already have a 2,048-byte bound and an allowlist, but they did not reject NUL or invalid UTF-8. The `book_uri` column is text with btree indexes and had no matching byte ceiling. The native API uses integer reading progress and configurable request/body limits; NeoDB's collection, review, and note field limits do not map directly to native fields.

The current implementation rejects unsafe/oversized book URIs before shelf lookup, locking, or removal queries, and drops unsafe presentation strings before JSONB storage. It retains the existing exact URI after validation and accepts the 2,048-byte boundary.

## Current source and qualification

The implementation patch against the refreshed QA capture is retained at `E:\codex-state\native-api-ui-neodb-uri-dataerror-20261023\unfathomably-be-implementation-batch-AM.patch` (SHA256 `f264db78b371d4bb14004ac544e447f292337102e68ae7cc4b0e5499bd333156`, 24,663 bytes).

| File | r5 captured SHA256 | Current SHA256 |
| --- | --- | --- |
| `lib/pleroma/book_shelf_entry.ex` | `d21fa745abbf143dcc9d688ac26b504afc26a13afaea680b1b8f18dfe1a744d1` | `8bc84aaf66c552f911644c92f0d6db3dee8f051fa8e180b8c17207d8a07d715b` |
| `lib/pleroma/web/activity_pub/indexed_id.ex` | `8dbc2c5dd9fe67b9e933848048da66c22c885a105f423a3347a8d59772705657` | `1e2088efc1421c2bcc3f5e19e0b6c0ef12f5a4d534ca5b447cb18bfc6b721f00` |
| `lib/pleroma/workers/receiver_worker.ex` | `bcb9de3103caa4eede1e0218f42cfde560bab4d8fdfb6314866933bab87d1b40` | `5a4ad3710911a572d492243db41601c6f0c894c8f22f9eb2e0bdf7104343f49c` |
| `test/pleroma/book_shelf_entry_test.exs` | `8ab2f49135c390bb7c65863c20f221b19a0cb30807fe76bef2d06ff7dc3a5c9f` | `5db32a3074adbef1212be88a3120148c1022986f567bb726efe9ba7031fa95a9` |
| `test/pleroma/web/activity_pub/decoded_storage_boundary_test.exs` | `85d0ce5bc9342319b4c5e9218c3b4d41193653c3923723c274f695eaf8c39b62` | `901dd04178de122f2f793a3cca41ac7b997ce993a92d175dc2444b9fd9b952a8` |

`mix format` completed on all touched files. The focused BE test invocation stalled before case output and was interrupted; this Windows host has no WSL or Docker runner. No test pass, compilation result, changelog publication, or live deployment is claimed. Both ledger rows remain open until scoped BE qualification completes. The refreshed full BE capture remains the pre-change baseline.

## Current source qualification update - 2026-10-23

The refreshed BE capture at E:\codex-state\unfathomably-be-neodb-scoped-20261023T134733Z-r4 contains 3,597 allowlisted files and the corrected Postgrex regression fixture. Its source archive SHA256 is e4781b21629d50887f8511d2bc600f657edbacac5efb3146568888191e30cb62; the source manifest SHA256 is b9c8bdc2c99ccc2fd6742f696d4f947ef7b406f7f4fff75ea59b340e7edb1465.

The current group cursor test selected for the refreshed capture is unchanged at SHA256 32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d. The focused BE invocation covered book-shelf storage, decoded ActivityPub storage and indexed-reference handling, and the group cursor test. It passed 102/102 cases with seed 0 and max_cases 1. The isolated runner used PostgreSQL 16 and was limited to one CPU. The focused log SHA256 is 2111db3fe486830ece91c41bb66f3813d3fb43c4945a04cc9d3b89fcb5841c18.

The captured runtime was Erlang/OTP 29.0.3, Elixir 1.20.1, and Mix 1.20.1. The project pins OTP 29.1.1, so this scoped pass does not clear the BE/FE release gate or HA rollout.

The decoded-storage test now constructs a Postgrex.Error with the message fields expected by Postgrex 0.22.4. The first scoped attempt used a one-connection test pool and stopped during Oban startup. A later attempt reached 102 cases but exposed that malformed exception fixture. The refreshed current-source run passed.

Ledger row 565 is now current-source scoped-qualified with release pending. Row 566 records the same scoped pass but remains qualification-open because catalogue, scraped-data, and API size-budget mapping is still outstanding. No full BE suite, FE qualification, changelog synchronization, or live deployment was completed in this batch.


## Current-source NeoDB JSON and catalogue boundary mapping - 2026-10-23

The prior row 566 note kept the candidate open while catalogue, scraped-data, and API field mapping remained unfinished. This current-source delta supersedes that qualification status.

- The native decoded ActivityPub path already rejects NUL and invalid UTF-8, bounds nested traversal, and preserves authenticated document bytes. Book-shelf URI validation runs before indexed lookups, locks, or removal queries; presentation strings have explicit bounds and reject unsafe text.
- NativeCatalog caps provider response bodies at 1,000,000 bytes, keeps at most eight candidates, bounds provider text fields and search queries, and now drops NUL-containing provider strings before returning a candidate. The new regression drops a candidate with NUL in its title and omits NUL artist, album, and genre values.
- NeoDB journal collection, review, and note limits do not map one-to-one onto native fields. Native book-shelf, catalog, ActivityPub, and Mastodon request fields keep their own schemas and bounds; the NeoDB numeric limits are not copied across unrelated fields.
- The r4 current-source capture plus two-file NativeCatalog overlay passed the formatter check and 117 focused cases across book-shelf storage, decoded storage, shared group-cursor scope, and NativeCatalog. Shared test SHA256 is `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`. Focused log SHA256 is `07cb49b4ea4fbfac99f7814feefd3e2e0e6ce9da96b9130ed5ad68927b8359d3`; receipt SHA256 is `859cee4913cc1f2fa4232b90e918ad7277bae98ccf33b6383c143c39bf574d56`.
- The isolated runner used PostgreSQL 16, one CPU, OTP 29.0.3, and Elixir/Mix 1.20.1; the project pins OTP 29.1.1. Row 566 is scoped-qualified with release pending. No full BE suite or HA deployment is claimed.
