# Upstream patch review - Batch AV

Date: 2026-10-23
Scope: Pixelfed media lifecycle candidates 678e56a and 3b758df from the 2026-10-01 ledger window.

## Candidates

### 678e56a - copy import media until the database transaction commits

Upstream commit: https://github.com/pixelfed/pixelfed/commit/678e56a17950920fdf77df6e2c1608bb39c73d3f
Primary diff SHA256: d3a516571046590986346cfd2fd43a2cd5e364464c9f3a5bba4a92087d514c4c

Pixelfed now copies import files before its database transaction and deletes originals only after commit. Failed imports remove only the new copy, leaving source files available for retry.

### 3b758df - scope import cleanup to top-level user directories

Upstream commit: https://github.com/pixelfed/pixelfed/commit/3b758dfeacf3f1646fdcfae088462e5f2f828737
Primary diff SHA256: 053157eb163ed15757350be29c23232c3429156a3e11374a55d2ae7a218fd592

Pixelfed's cleanup command now reads only `imports/{user_id}` directories; recursively interpreting nested folder names as user IDs could otherwise delete valid user import trees.

## Native owner and safety comparison

Unfathomably's local upload migration transfers regular file leaves through the selected uploader. It walks flat names, UUID directories, and hash shards without treating folder names as owners. Source deletion is optional and file-scoped; a failed or timed-out upload cannot authorize cleanup. After uploader acknowledgement, the migration snapshots the source, renames it into a protected per-file recovery directory, verifies file identity and SHA-256, then removes the quarantined copy. A concurrent replacement is preserved rather than deleted. The command rejects aliased filesystem roots and non-regular children, and replicated-root deletion requires explicit operator acknowledgement.

The existing migration tests cover nested siblings, flat and sharded files, failed transfers, callback exceptions, timeouts, symlink rejection, replacement races, recovery directories, and filesystem-root boundaries. These controls already cover the data-loss invariants behind both Pixelfed changes; there is no Pixelfed `imports/{user_id}` tree or directory-cleanup command to port.

## Current source and qualification

The following current BE implementation and regression files match BE capture r5 byte-for-byte:

| File | SHA256 |
| --- | --- |
| `lib/mix/tasks/pleroma/uploads.ex` | `7e10cec8e70c6bdc656fa8b260b5cd5035793d932c6fd005c9b26a792597c902` |
| `test/mix/tasks/pleroma/uploads_test.exs` | `82a6145fe45f9299ebba028661bbb92c74fca7fa216562be883c89d07fe182a5` |
| `lib/pleroma/uploaders/local_migration.ex` | `c4e544fe66c5323eba31cfb7408c26a0148961f909f48197887ae1a61e9f53c5` |
| `test/pleroma/uploaders/local_migration_test.exs` | `90ed80870962b9d205f8f98f4bc40f376081e389a184f11ae43f1790def171dd` |
| `test/pleroma/uploaders/migration_root_boundary_test.exs` | `85816ceded88e6ccae69152cdb349cd540751a71b7553912662f835de8473e3f` |
| `test/pleroma/uploaders/local_replica_boundary_test.exs` | `9eb90ecdd3a8a0be3be0970b2d8f849e0299bc209dc0725aabef65b2a2e7198e` |

The ledger records prior focused migration checks as passing; this review did not rerun them. The current full BE capture remains non-green at 12,604/12,623 passed, 19 failures and 107 excluded on OTP 29.0 versus pinned 29.1.1. This closes the source-owner comparison only; consolidated release qualification and HA rollout remain pending. No live media, product source, changelog, build artifact, or live node changed in this review.
