# Upstream patch review - Batch AN

Date: 2026-10-23
Scope: NeoDB candidate 21f0b6c from the 2026-10-01 ledger window.

## Candidate 21f0b6c

Upstream commit: https://github.com/neodb-social/neodb/commit/21f0b6c54f9789c90c493e6efc68c3db7762f0cd
Primary diff SHA256: d175f08fa9b295e07c3142d397e9a88f6cfe1ffe8d21d02b8f63a5d97a820574

The upstream change batches post and active-pin reads before reconciling a remote identity's pins. Unfathomably stores a bounded featured collection snapshot in the actor's JSONB `pinned_objects` field rather than NeoDB's `PostInteraction` rows, so the internal storage sequence does not map directly.

Native collection refresh only writes after the fetched collection is complete, within the 150-distinct-item bound, and still authoritative for the same actor. A complete empty collection clears pins; a failed later page or oversized collection leaves the current state intact. The row lock rechecks collection authority and unchanged membership preserves pin timestamps.

Post hydration already uses `Object.get_cached_by_ap_ids/1` for a batched cache lookup and one database projection for cache misses, then queues missing references through `RemoteFetcherWorker.enqueue_many/1`. Existing authored tests cover batch hydration, complete-empty clearing, partial-page failure, item limits, timestamp preservation, and stale-collection races. No upstream behavior requiring a native code change was found.

## Current source and qualification

The relevant source and tests match refreshed BE capture r5:

| File | SHA256 |
| --- | --- |
| `lib/pleroma/object.ex` | `7b2e48474a583797c41006718428209ac0535ff9ac94621725ae6db57fe6fbb3` |
| `lib/pleroma/web/activity_pub/activity_pub.ex` | `c15e29c1d077f76140abb8c1a1d993d0d05984d94aeab96b8a9515d4526c993c` |
| `lib/pleroma/workers/actor_collection_refresh_worker.ex` | `595395867fd694acfe49a6ba2e8afccc11b0ecec114f380fe777852014a6e5fe` |
| `lib/pleroma/workers/remote_fetch_scheduler.ex` | `160a5c7e81c6919d531eb7fb1d32fa580e0916f91807b0b43c9f7ecf5f587cda` |
| `test/pleroma/web/activity_pub/featured_envelope_test.exs` | `0d2053e8e3d524976464419edbd7c8455a2647686e72e6b3945bb680b46747bd` |
| `test/pleroma/workers/featured_snapshot_integrity_test.exs` | `f14acb83342df678578f8172f9bae47eb4e01717310dd8314c61d757f1536e15` |

The full BE capture is globally non-green (12,604/12,623 passed, 19 failed, 107 excluded) and its summary does not provide a candidate-specific test result. This is a source-level existing-owner disposition only; release qualification remains pending. No product source, changelog, build artifact, or live node changed.