# Federation retry integrity

ReceiverWorker uses the configured finite Oban attempt budget (normally five)
and its normal backoff. It does not retry inline, extend budgets, replace the
queue, or reinterpret every SQL exception as temporary. Raised programming
errors remain visible to the executor. Permanent constraints, permissions and
invalid data are not included in the structured transient SQL-code allowlist.

Known connection outages and structured serialization, deadlock, lock-pressure,
server shutdown, capacity and connection-failure results must remain retryable
even if an inner pipeline wraps them as validation results. Remote JSON cannot
supply Elixir exception structs. Wrapper inspection is limited to eight known
pipeline layers and does not inspect arbitrary payload fields.

A bounded multi-object Announce is processed with stable per-item IDs and the
original addressed-inbox context. Each returned failure is classified separately.
Any retryable child takes precedence over terminal siblings; rejected children
are not accepted, and completed children encounter ordinary duplicate handling
on the next attempt. No signature, audience or containment check is bypassed.
Successful results retain wire order. An exception still propagates normally.

Oban 2.24 appends the error record for each failed attempt using SQL concatenation.
Error-based janitor heuristics inspect the final record, not every earlier
failure. PostgreSQL to_jsonb normalizes both SQL arrays and JSONB arrays before
negative-index selection; an empty history yields an empty diagnostic. Database
exception names conservatively exclude current failures from these textual
terminal heuristics, leaving the actual worker's bounded retry policy in charge.
This is not evidence that every Postgrex error is transient. Explicit age-based
retention and normal executor exhaustion remain unchanged.

Tests use the reusable private PostgreSQL fixture for persisted cleanup histories
and mocked remote delivery for batch result ordering. They do not publish posts,
contact peers, run maintenance DDL, or claim a complete interoperability sweep.

Peer lesson: Pixelfed 7dbfc3acad3d5841c14c9e8c658b638c4d13c251 preserves
queued publication through transient infrastructure errors. Native SQL-code and
validation boundaries are deliberately narrower than its QueryException match.

<!-- end of FEDERATION_RETRY_INTEGRITY.md -->
