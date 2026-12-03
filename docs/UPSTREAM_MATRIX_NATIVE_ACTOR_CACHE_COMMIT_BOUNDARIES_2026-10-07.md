# Native actor cache commit boundaries

The retained Pixelfed place-cache invalidation finding also applies to native
account identity caches. This is a fresh native owner comparison, not another
counted upstream commit review.

Account cache writes and invalidations now wait for the owning repository's
outer commit. Refresh callbacks capture identity fields and reload persisted
state rather than publishing a caller's older profile snapshot. AP identity,
database ID and nickname reads bypass shared cache inside a transaction.
Cold identity refills and mutations share a node-local account lock. Nickname
discovery stays outside that lock, and aliases use the existing resolver rather
than gaining an indefinite alternate-name cache entry.

Qualification passed 305 distinct cases: 25 new account-cache regressions,
215 retained account tests and 65 retained object/repository/lock cases. There
were no skipped or excluded cases. The original account owner failed both
actual data-value controls: uncommitted profile publication and stale cold
refill after a completed update. Warnings-as-errors compilation and scoped
formatting passed. The private PostgreSQL instance was independently confirmed
stopped afterward; the source, dependency, build and database trees were reused.

These are scoped results, not complete release or production deployment proof.

Still open: separate relationship policy/following caches, Worlds projections,
cross-node invalidation and durable recovery if a publisher dies after SQL
commit but before cache effects run. This process-local journal is not a durable
outbox and the account lock is not a distributed cache-coherence guarantee.

No production account, post, follow or reaction is created by these tests.

<!-- end of UPSTREAM_MATRIX_NATIVE_ACTOR_CACHE_COMMIT_BOUNDARIES_2026-10-07.md -->
