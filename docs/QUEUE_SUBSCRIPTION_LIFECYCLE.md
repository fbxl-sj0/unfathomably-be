# Queue subscription lifecycle

Fedify commit `40d04aef4365fbe53b44384715dcd9adb2b9ceb9` repairs a detached
`UNLISTEN` promise. Unfathomably uses a different ownership model:

- Repo starts before Oban and therefore stops after it.
- Oban starts its notifier before queue infrastructure, so the notifier stops last.
- Queue watchmen drain active work before producers and their task supervisors stop.
- Connected subscription calls reply after Postgrex supplies a query result.
- Offline registration is local state, replayed on connection; removing it before
  connection must not create a delayed subscription.
- Stopping the notifier closes its dedicated SQL connection and releases its
  subscriptions. It does not borrow a connection from the application SQL pool.

Keep PromEx before Repo: it must attach before Ecto emits initialization telemetry.
Do not reorder it merely to resemble another project's queue implementation.

The locked Oban PostgreSQL notifier discards SQL errors in its subscription result
callback. `Pleroma.Oban.Notifiers.Postgres` preserves that notifier's public return
contract, reconnect policy, local subscriber ownership and wire implementation,
but reports each such error. A success-shaped return is not evidence that a
failed subscription command succeeded on PostgreSQL.

Diagnostics contain a bounded SQLSTATE and a pending-call boolean, never SQL,
server error details, credentials or notification bodies. The telemetry event is
`[:pleroma, :oban, :notifier, :query, :exception]`, with `%{count: 1}` and metadata
`%{sqlstate: code, pending_call: boolean}`. This is observability, not a new retry
engine or an assertion that all database errors have been repaired.

The application resolves Oban's effective notifier at startup. Only the standard
PostgreSQL notifier is instrumented; PG and custom notifiers retain their options.
No ConfigDB rewrite, new setting, migration, or PostgreSQL queue is required.

This adapter intentionally delegates implementation details to the locked Oban
version. Dependency upgrades must retain the lifecycle regression coverage.

<!-- end of docs/QUEUE_SUBSCRIPTION_LIFECYCLE.md -->
