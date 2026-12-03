# Upstream patch review - Batch AP

Date: 2026-10-23
Scope: NeoDB candidate 0f2b4dc from the 2026-10-01 ledger window.

## Candidate 0f2b4dc

Upstream commit: https://github.com/neodb-social/neodb/commit/0f2b4dc9a1b45f46f641afe8374a98f9254b2450
Primary diff SHA256: eb266d519ad47cec231a66d2829e2575f3a0c68b99811a8caa295ea0547811f3

NeoDB replaces per-tag writes with a normalized, deduplicated bulk lookup/insert and one state transition for outdated hashtags. It trims a leading `#`, lowercases, and truncates to the upstream `MAXIMUM_LENGTH`; that length rule is not imported because it is not part of the native storage contract.

Unfathomably extracts optional ActivityPub hashtag names without failing the whole object on malformed entries. `Hashtag.get_or_create_by_names/1` filters non-binary and empty values, normalizes and deduplicates names, sorts them for stable lock order, bulk inserts with conflict handling, and takes key-share locks through the caller's object-association transaction. One bounded retry handles a concurrent prune between insert and lock. Empty or malformed-only input returns without starting a transaction.

Existing tests cover canonical deduplication, malformed optional entries, empty batches, invalid batch types, repeated calls, object creation and object edits. The source and tests match BE capture r5. This is an existing-owner disposition; no code change or candidate-specific test result is claimed.

## Current source and qualification

| File | SHA256 |
| --- | --- |
| `lib/pleroma/hashtag.ex` | `67b945705843058b5c1c74ce1a7d33d0bd0dee50e1df70da6697412b580292ee` |
| `lib/pleroma/object.ex` | `7b2e48474a583797c41006718428209ac0535ff9ac94621725ae6db57fe6fbb3` |
| `test/pleroma/hashtag_batch_test.exs` | `d9487f36c0e8c4540c47d3a63ae5c69b1c13661c6fdac5497f8871288ba6ec28` |
| `test/pleroma/hashtag_identity_integrity_test.exs` | `3674be0c378478478216c057422058a6b55d9d59a00b8cee09697f8f5e19445f` |

The BE capture remains globally non-green and does not provide per-file results. The ledger closure records existing native ownership only; global release qualification remains pending. No product source, changelog, build artifact, or live node changed.