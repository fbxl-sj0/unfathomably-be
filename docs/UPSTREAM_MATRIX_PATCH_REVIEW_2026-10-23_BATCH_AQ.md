# Upstream patch review - Batch AQ

Date: 2026-10-23
Scope: NeoDB candidate f3aa15b from the 2026-10-01 ledger window.

## Candidate f3aa15b

Upstream commit: https://github.com/neodb-social/neodb/commit/f3aa15b0b4dc7217a6229abb703e3c8f0c0272a3
Primary diff SHA256: 2db6e568bae7355e9e790d12dc61bba59f04529bf9ccb3f0c26f5335e8f3d494

This commit combines four NeoDB-specific repairs: normalize legacy IMDb rich-text values in the catalog database, offer an idempotent batched metadata backfill with optional orphan cleanup, roll back catalog rows when post-insert schema validation fails, and continue an archive import when one external site lookup raises.

Unfathomably keeps received ActivityPub data in JSONB and does not have NeoDB's relational `Item`/`ExternalResource` catalog or archive-import site registry. Its bounded `NeoDBMetadataText` read path handles known legacy shapes for display (16 KiB encoded input, 32 labels, four wrappers), never evaluates Python syntax, and does not rewrite signed object data. The local book shelf stores user references by URI, so importing NeoDB's catalog-row rewrite or orphan deletion would target the wrong records. No native database evidence establishes orphaned local library rows to remove. The upstream backfill and importer changes therefore have no matching persistent data owner here.

The native object/hash association write path already has explicit transaction boundaries, but that does not claim behavioral equivalence to NeoDB's catalog-index cleanup on its unrelated schema failure path. The native read-time recovery provides the needed UI behavior while preserving original remote bytes.

## Current source and qualification

Relevant source and decoder tests match BE capture r5:

| File | SHA256 |
| --- | --- |
| `lib/pleroma/neo_db_metadata_text.ex` | `9083c6023f449503dd472cb7b871b197e5dcf2c89319f9ce2795be5cb4736a4e` |
| `test/pleroma/neo_db_metadata_text_test.exs` | `a5791e63f04a741371094dda82f0a4e33b717e30059ecefdeaaea509e920185d` |
| `test/pleroma/neo_db_metadata_text_projection_test.exs` | `8dfa7fd294518c02cff1c34753b4dd3836a97e9a53dc056f30437d0f23222f19` |
| `lib/pleroma/object.ex` | `7b2e48474a583797c41006718428209ac0535ff9ac94621725ae6db57fe6fbb3` |

No durable backfill or orphan-deletion work is claimed. The full BE capture is globally non-green and does not provide a candidate-specific result; release qualification remains pending. No product source, changelog, build artifact, or live node changed.