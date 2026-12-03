# Upstream patch review - Batch AX

Date: 2026-10-23
Scope: Pixelfed scheduled media-move candidate `3c9a8d2` from the 2026-10-01 ledger window.

## Candidate 3c9a8d2 - prevent duplicate scheduled cloud migrations

Upstream commit: https://github.com/pixelfed/pixelfed/commit/3c9a8d22fe80de5261636c3f097603ba30a3baa0
Primary diff SHA256: `e0ee393240d6b72d85ac2c86b7195696a72f7179475da784312091e81b3feb19`

Pixelfed adds `onOneServer()` and `withoutOverlapping(3600)` to an hourly local-to-cloud media-move schedule. Its new test asserts that the event is registered and has the one-server flag; it does not exercise overlapping execution or multi-node media preservation.

Unfathomably does not schedule a local-to-cloud migration. Its `mix pleroma.uploads migrate_local <uploader>` command is explicitly operator-invoked and processes the configured local media root. The HA operations guide requires coordinating both nodes and pausing replication before destructive cleanup. A single-server schedule would not cover both local media roots and cannot replace this operator boundary. Since no recurring media-move event exists, there is no duplicate scheduled invocation to guard against.

This closes the exact Pixelfed scheduler change as having no direct native scheduled-job owner. It does not close the separate need for cluster-wide destructive-migration coordination or custom replica-marker handling; those remain governed by the native media-migration owner.

## Current source and capture

All source and test files below were rehashed in the canonical BE tree and compared byte-for-byte with BE capture r5.

| File | SHA256 | Capture match |
| --- | --- | --- |
| `lib/mix/tasks/pleroma/uploads.ex` | `7e10cec8e70c6bdc656fa8b260b5cd5035793d932c6fd005c9b26a792597c902` | yes |
| `test/mix/tasks/pleroma/uploads_test.exs` | `82a6145fe45f9299ebba028661bbb92c74fca7fa216562be883c89d07fe182a5` | yes |
| `lib/pleroma/uploaders/local_migration.ex` | `c4e544fe66c5323eba31cfb7408c26a0148961f909f48197887ae1a61e9f53c5` | yes |
| `test/pleroma/uploaders/local_migration_test.exs` | `90ed80870962b9d205f8f98f4bc40f376081e389a184f11ae43f1790def171dd` | yes |
| `docs/administration/CLI_tasks/uploads.md` | `abf1bde12e38b29b07bc536122c1abc2248fcd4a3aac15b6274a836b369e23ae` | yes |

This review did not rerun tests. The refreshed full BE capture remains non-green at 12,604/12,623 passed, 19 failed and 107 excluded on OTP 29.0 versus the pinned 29.1.1. No product source, changelog, build artifact, or live node changed.
