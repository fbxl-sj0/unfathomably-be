# Native relationship cache boundaries

The retained Pixelfed post-save invalidation lesson also applies to native
block, mute, friend and following projections. This is a native owner comparison,
not another counted review of its already captured primary commit.

Block/mute mutation owners now request invalidation themselves, so imports and
protocol reconciliation cannot bypass it by avoiding the public User APIs.
Effects wait for the outer SQL commit and successful no-op deletes can evict
historical stale projections. Transaction-local reads use their own SQL
connection instead of a Cachex courier and never publish uncommitted policy.

Cold policy/friend refills and physical-target cleanup share a node-local
membership barrier before taking the account lock. This closes the previously
uncached-key race that a scan of warm entries alone cannot find. The scan is
still paginated and does not clear unrelated profiles. Following retains its
configured TTL; profile changes evict its actual separate cache namespace and
refill from current persisted local/invisible state.

Friends are loaded lazily rather than queried during every profile refresh.
Cache mutation failures retain bounded diagnostics instead of disappearing
behind later successful cache writes. A completed SQL write is not falsely
reported as rolled back because its cache effect fails.

Qualification passed 358 distinct cases with no skips or exclusions: 36 new
relationship-cache cases, 25 retained account-cache cases, 215 retained account
tests, 17 retained relationship tests and 65 retained object/repository/lock
cases. Four actual original-value failures were proved: direct block/mute writes
left warm empty policy, transaction-local following returned stale shared
addresses, and cleanup missed a pending uncached policy refill. Scoped formatting
and warnings-as-errors compilation passed. The one private PostgreSQL instance
was independently confirmed stopped afterward; no full build/database copies
were created.

The initial test generator used the reserved Elixir `@type` attribute and
stopped before controls ran. Correcting that test-only attribute let the required
controls and complete scoped run execute. No runtime repair or required-case
exclusion was used to obtain the pass.

Cross-node invalidation, durable publisher-death/eviction recovery, Worlds
projections and complete rollout qualification remain open. Follow-relationship
stream publication before outer commit and target-address cleanup for the
separate following cache still need comparison; these local locks do not prove
distributed cache coherence or a durable event outbox.

<!-- end of UPSTREAM_MATRIX_NATIVE_RELATIONSHIP_CACHE_BOUNDARIES_2026-10-07.md -->
