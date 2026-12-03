# Remote fetch scheduling and recovery

Remote-object and quote fetches share a scheduler for quotes, profile pins,
followed outboxes, imported threads, reply backfills and FediBuzz discovery.
Available, scheduled, executing, retryable and suspended work is reused regardless
of age. Depth and discovery source do not create competing fetch identities;
ordinary, thread and quote operations remain distinct.

Completed, cancelled and discarded jobs suppress repeated requests for five
minutes by default. The latest outcome timestamp, rather than insertion alone,
prevents a delayed job from provoking an immediate retry. After the window, a
later request can create fresh work without deleting history. This is bounded
retry eligibility, not automatic polling of every historical object.

```elixir
config :pleroma, Pleroma.Workers.RemoteFetchScheduler,
  terminal_cooldown_seconds: 300
```

Positive integer overrides are capped at one day. Invalid values retain the
default. Existing worker retry configuration and collection pacing still apply.
The pure worker `new/2` constructor keeps incomplete-job uniqueness. Application
callers should use `RemoteFetcherWorker.enqueue/2`, `/3` or `enqueue_many/1`
for both layers.

Outside a parent transaction, scheduling uses ordered transaction-scoped
PostgreSQL advisory locks shared by both HA nodes, plus Oban incomplete-job
uniqueness. Inside a parent transaction, it stores a durable plan instead of
acquiring target locks. No network fetch runs inside either scheduler path.
A five-second query limit bounds database waits. Multi-target and independent
process concurrency controls complement, but do not replace, HA release tests.

Quote diagnostics identify the job rather than its potentially private URL.
Duplicate requests do not repeat queued-work messages. Scheduling failures remain
warnings. Signature validation, origin containment, private-network protection,
visibility and terminal failure classifications are not relaxed.

## Related fetches and transaction order

Use `RemoteFetcherWorker.enqueue_many/1` for a producer's related targets.
Each request is `{operation, parameters}` or `{operation, parameters, options}`.
The scheduler validates every request before writing. Outside a parent
transaction it acquires distinct identity locks in canonical numeric order and
returns stored fetch jobs in input order. Inside a parent transaction it returns
a list containing one durable plan for the batch. Per-request delays, retry
settings and quote/thread modes remain independent.

Stored-object creation batches missing quotes and explicit reply identifiers
through `RemoteObjectFetchRequests`. Featured pins, bounded outbox history and
reply-collection backfills also submit a complete batch instead of taking locks
in remote wire order. Incoming creation rolls back on transient enqueue failure;
backfill workers return errors so Oban can retry rather than silently advancing.

Oban Basic may report a conflict with no stored job ID when its own lock is
busy. That is not durable success: the scheduler rolls back the batch and returns
`:enqueue_busy`. A later insert error likewise rolls back earlier batch inserts.

Repeated single enqueue calls inside an outer transaction are also deferred.
Their plans cannot hold earlier target locks while later references are found.
Callers must still propagate scheduling failures rather than committing a
changed object whose promised fetch intention was not stored.

Configured WorkerHelper retry settings retain their existing precedence over
caller max_attempts options. Per-request delay and priority remain unchanged.

## Durable handoff from outer transactions

Related requests found inside a database transaction now return one durable
RemoteFetchPlanWorker job. It is inserted with the parent and rolls back with
it; no fetch-target locks survive across nested reference discovery. After
commit, the plan worker submits the complete request set to the ordered fetch
scheduler. Relative delays are saved as absolute scheduled timestamps.

Plans deliberately do not contend on uniqueness within the parent transaction.
Their actual fetch targets remain deduplicated. A failed handoff returns a
retryable error while its committed plan remains durable; malformed descriptors
cancel. Plans refuse recursive execution inside another transaction.

<!-- end of remote-fetch-scheduling.md -->
