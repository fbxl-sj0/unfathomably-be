# Native follow stream commit boundaries

The retained post-save invalidation comparison also exposed follow events
published while an enclosing SQL transaction could still roll back. Cache
publication alone did not prevent clients from seeing these intermediate events.

The repository now keeps transient local stream effects separately from cache
effects. Both wait for the outer commit; caches finish first and repeated stream
keys retain only the final event for one transaction. Exceptions and failed
Multi steps discard the journal. Stream failures are diagnostic failures, not
false claims that already committed SQL was rolled back.

Follow events capture account IDs and reload their current persisted profiles
and relationship state after commit. A duplicate insert that leaves a pending
row unchanged no longer advertises acceptance or triggers accepted-peer discovery.
Deleted actors do not become phantom stream profiles.

This mechanism is intentionally best-effort WebSocket fanout, not a durable
federation outbox. Publisher death after commit, cross-node cache invalidation,
durable repair and the remaining Worlds/target-address owners still require
their own qualification and implementation. Scoped results are recorded in the
audit checkpoint; no production content is created by these tests.

<!-- end of UPSTREAM_MATRIX_NATIVE_FOLLOW_STREAM_COMMIT_BOUNDARIES_2026-10-07.md -->

## Counter and wire qualification follow-up

The full scoped cohort passes 453 distinct cases, with no skips or exclusions.
Five original-code controls separately prove premature rollback-visible updates,
false accepted state, false accepted-peer discovery, and stale follower/following
counter writes. The first repaired run retained two failures instead of hiding
them: the stale-counter bug and a wire expectation for an uncommitted pending
state. The counter owner now forces only its computed counter field; the wire
tests require one committed acceptance and still require pending delivery for
a locked account.

Both original-control runs and the final scoped run use the same isolated
PostgreSQL/build environment. Warning-as-error compilation and touched-owner
format checks pass. The private PostgreSQL instance is independently stopped.
These local best-effort stream callbacks are not a durable outbox; cross-node
coherence, process-death recovery, full release qualification and rollout remain
open. No production post, follow, reaction, DM, account or token was created.

<!-- end of UPSTREAM_MATRIX_NATIVE_FOLLOW_STREAM_COMMIT_BOUNDARIES_2026-10-07.md -->
