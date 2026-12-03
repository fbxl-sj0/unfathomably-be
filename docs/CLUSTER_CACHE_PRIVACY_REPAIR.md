# Committed privacy cache repair

Normal account and object cache eviction remains fast and post-commit. Public
audience withdrawal and public-object deletion also retain a repair job in the
same PostgreSQL transaction. A rollback therefore leaves no repair; a writer
dying after commit leaves a job another worker can execute.

## Scheduling and claim ordering

The scheduler serializes decisions with a transaction-scoped advisory lock.
With the native Oban Basic engine it locks an existing pending repair row.
Basic claims jobs with `FOR UPDATE SKIP LOCKED`, so it cannot claim that row
before the mutation transaction commits. Executing jobs are never reused: a
new mutation retains another pending repair rather than joining an already
running cache clear. Other engines receive a separate durable privacy repair
instead of assuming the same claim-lock behavior.

The job contains only the fixed recovery operation. It retains no object IDs,
actor identities or deleted content. Ordinary creates and edits do not enqueue
repair jobs. Existing immediate object/response eviction and authoritative
visibility checks remain in place.

## Operation and rollout

Keep `cache_repair: 1` in the effective Oban queues, including any operator-owned
queue override. The queue is deliberately separate from `background`: an older
backend cannot claim the new worker during a rolling upgrade. Verify that the
queue is running on each upgraded node before calling a rollout complete.

The worker uses the existing cache-recovery loader barrier locally and on
connected BEAM peers. Cache clear failures or a missing configured HA node
snooze recovery for 30 seconds rather than exhausting retries during an outage.
Unexpected worker failures retain Oban's bounded retry and Lifeline behavior.
Each attempt has a two-minute worker timeout and a bounded peer RPC round.

This is not a distributed transaction or an ability to recall bytes already
delivered. Network partitions and in-flight browser responses still require
the existing authoritative visibility checks and rejoin barriers. No migration
or separate event table is required.

<!-- end of CLUSTER_CACHE_PRIVACY_REPAIR.md -->
