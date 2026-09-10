# Optimizing PostgreSQL performance

Pleroma performance is largely dependent on performance of the underlying database. Better performance can be achieved by adjusting a few settings.

## PGTune

[PgTune](https://pgtune.leopard.in.ua) can be used to get recommended settings. Be sure to set "Number of Connections" to 20, otherwise it might produce settings hurtful to database performance. It is also recommended to not use "Network Storage" option.

## Application connection pool

Unfathomably's browser requests, ActivityPub inboxes, Oban workers, metrics,
and protocol bridges share the Ecto Repo pool. The default pool size is 10,
which is appropriate for small installations. A federation-heavy server can
exhaust that pool even when PostgreSQL itself remains healthy.

Check for `connection not available and request was dropped from queue` before
changing the pool. Increasing `queue_target` lets callers wait longer but does
not create database capacity, and increasing the pool cannot repair a slow or
missing-index query. Inspect both queue pressure and slow query plans.

Keep connections in reserve for migrations, administrative sessions, and
recovery. For example, a dedicated PostgreSQL server with
`max_connections = 25` can use a 15-connection application pool while leaving
10 connections outside the application:

```elixir
config :pleroma, Pleroma.Repo,
  pool_size: 15,
  queue_target: 2_000,
  queue_interval: 1_000

config :pleroma, :dangerzone, override_repo_pool_size: true
```

The danger-zone acknowledgement is required because an oversized Repo pool can
prevent maintenance or recovery access. Measure the host before applying this
example; do not copy it to a shared or memory-constrained PostgreSQL server.

## Disable generic query plans

When PostgreSQL receives a query, it decides on a strategy for searching the requested data, this is called a query plan. The query planner has two modes: generic and custom. Generic makes a plan for all queries of the same shape, ignoring the parameters, which is then cached and reused. Custom, on the contrary, generates a unique query plan based on query parameters.

By default PostgreSQL has an algorithm to decide which mode is more efficient for particular query, however this algorithm has been observed to be wrong on some of the queries Pleroma sends, leading to serious performance loss. Therefore, it is recommended to disable generic mode.


Pleroma already avoids generic query plans by default, however the method it uses is not the most efficient because it needs to be compatible with all supported PostgreSQL versions. For PostgreSQL 12 and higher additional performance can be gained by adding the following to Pleroma configuration:
```elixir
config :pleroma, Pleroma.Repo,
  prepare: :named,
  parameters: [
    plan_cache_mode: "force_custom_plan"
  ]
```

A more detailed explaination of the issue can be found at <https://blog.soykaf.com/post/postgresql-elixir-troubles/>.

## Example configurations

Here are some configuration suggestions for PostgreSQL 10+.

### 1GB RAM, 1 CPU
```
shared_buffers = 256MB
effective_cache_size = 768MB
maintenance_work_mem = 64MB
work_mem = 13107kB
```

### 2GB RAM, 2 CPU
```
shared_buffers = 512MB
effective_cache_size = 1536MB
maintenance_work_mem = 128MB
work_mem = 26214kB
max_worker_processes = 2
max_parallel_workers_per_gather = 1
max_parallel_workers = 2
```
