# Upstream patch review - Batch AR

Date: 2026-10-23
Scope: NeoDB candidate 0be801c from the 2026-10-01 ledger window.

## Candidate 0be801c

Upstream commit: https://github.com/neodb-social/neodb/commit/0be801c7e7476aa4eb551bff8359bbfcc4de8688
Primary diff SHA256: 4b7e76457f20edda082d30071034312a062206ae360ac51d2d256729b3508546

The patch replaces Typesense reads in NeoDB's existing item-post and link-timeline endpoints with relational queries. It applies visibility filtering, deduplicates mark/comment posts through their canonical piece, chooses the latest extant post, and orders/paginates the visible source rows. It does not add a route or wire field.

Unfathomably has no matching item-UUID posts or external-resource timeline endpoint and does not depend on Typesense for its cultural feed. The closest client-facing owner, `NeoDBActivityDiscovery`, already queries PostgreSQL, requires a public Create envelope and matching canonical `relatedWith` reference, removes duplicate public Create envelopes before pagination, applies discovery blocks before the page limit, and retains stable timestamp/ID ordering. The client feed is reached through `NativeDiscovery`. Adding item-specific endpoints would be a separate API feature beyond this upstream query refactor.

## Current source and qualification

The relevant source and tests match BE capture r5:

| File | SHA256 |
| --- | --- |
| `lib/pleroma/web/activity_pub/neo_db_activity_discovery.ex` | `884c4e6b18184b3ce5a13ebf6f475e13486f8d1014901010880c6df8d8e2896b` |
| `lib/pleroma/web/activity_pub/native_discovery.ex` | `51999b9f78e2ea1a9e22181f936b04cb7573c88a6ec35dbbae6c0fa21d95f40c` |
| `test/pleroma/web/activity_pub/native_cultural_discovery_page_test.exs` | `d6baf043dd4e781858d51ac04a3970c0f84f7e715c3b293d7a268fbc622fefef` |
| `test/pleroma/web/activity_pub/neo_db_author_identity_test.exs` | `9414a20c3b4369cf898bf7b61bb17a368577dc37a101c03fd86985031dc8f84f` |

The tests cover public envelope eligibility, duplicate pagination, anonymous output, and block filtering. The full BE capture remains globally non-green and provides no candidate-specific result. This closes the source comparison only; release qualification remains pending. No product source, changelog, build artifact, or live node changed.