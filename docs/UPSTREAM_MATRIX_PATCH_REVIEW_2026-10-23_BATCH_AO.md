# Upstream patch review - Batch AO

Date: 2026-10-23
Scope: NeoDB candidate 431106f from the 2026-10-01 ledger window.

## Candidate 431106f

Upstream commit: https://github.com/neodb-social/neodb/commit/431106f301752d9f9d83e4535fc0767738111048
Primary diff SHA256: 8c0c8cb306b88ebc9f50edfbdd06a1b816718a94d7cbc290458c13150ec7a20a

The patch changes NeoDB's relational catalogue lookup for `withRegardTo` references: it gathers valid URLs, resolves canonical and `/~neodb~/` aliases in bounded groups of 1,000, and reuses the result while syncing collection and shelf members. It does not change the collection wire protocol or add complete snapshots, Add/Remove delivery, or page fetching.

Unfathomably has no Django `Item`/`ExternalResource` catalogue table or equivalent remote shelf sync routine. Its nearest user-facing owner is `NeoDBCollectionProjection`: it reads received public roots and up to four cached pages, bounds each request to 20 collections and 40 members, resolves all cached catalogue aliases in one SQL `IN` lookup, preserves member order, and leaves missing or conflicting typed references unresolved. The same projection does not fetch remote pages during rendering. `ReadingCollectionMembership` separately handles authorized BookWyrm Add/Remove events with a collection row lock and bounded member state.

This is an existing-owner disposition for the specific per-member lookup optimization. Adding durable remote collection synchronization would be a different feature with different source-authority and cache contracts; this upstream patch does not supply those semantics.

## Current source and qualification

The relevant native source and tests match BE capture r5:

| File | SHA256 |
| --- | --- |
| `lib/pleroma/web/activity_pub/neo_db_collection_projection.ex` | `68c2582d9f9a7057dd666006833c2736b0e1cd45d2abacfe75650d3a835a3e62` |
| `lib/pleroma/web/activity_pub/reading_collection_membership.ex` | `ee6d546b2d7298606cd5d3857f10633c3c6de6216141058108894b98b2861d5b` |
| `test/pleroma/web/activity_pub/neo_db_collection_projection_test.exs` | `88c87e5d9d3f4a9672a45ebc61bf388ef0b24cde4ccaabca1ca3839c14412570` |
| `test/pleroma/web/activity_pub/neo_db_collection_page_chain_test.exs` | `38ad6306a050cccf2e2dc032e5e12e3dd5e5de884deb1fab3db426bfd86e361b` |
| `test/pleroma/web/activity_pub/side_effects_boundary_test.exs` | `20774a4931f55d7c9605f8c8291ad18071e9140d0f0c1fa01366f3d68927f2db` |

Existing cases cover one catalogue query for 20 inline collections, bounded ordered member projection, page-chain completion, cycles, origin and owner checks, and unresolved references. The BE capture is globally non-green and provides no candidate-specific result. This note does not claim a scoped test pass, remote collection persistence, or release readiness. No product source, changelog, build artifact, or live node changed.