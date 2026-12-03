<!--
Project: Unfathomably peer audit
File: UPSTREAM_MATRIX_NATIVE_OBJECT_CACHE_COMMIT_BOUNDARIES_2026-10-07.md
Purpose: Document the native transaction/cache comparison and its exact limits.
Responsibilities: Persistence ordering, refill exclusion and remaining HA work.
Excludes: A claim that every native cache or the complete release is qualified.
-->

# Object cache commit boundaries

Pixelfed's [post-save place-cache repair](https://github.com/pixelfed/pixelfed/commit/c32642e686d1f6765bccb650d687d1c2b8a6a5c4)
invalidates old and new place lists after a status is saved, rather than before a
concurrent reader can rewarm them. Native preview publication was already
repaired; that did not establish correct commit boundaries for every object.

The native object writer still published Cachex entries inside its row-lock
transaction. A surrounding transaction could subsequently roll back, leaving
another request able to see data that had never committed. A cold reader could
also publish an older row after an invalidator had returned.

The repository now collects idempotent keyed cache effects until the outermost
successful `transact/2`. The installed Ecto implementation routes legacy
`transaction/2` through this entry point, including function and Multi forms.
Rollbacks and exceptions discard the journal; repeated owners coalesce. These
callbacks are not a durable event outbox and have no inter-key ordering contract.
They capture identifiers rather than retaining every mutated object body.

Object reads inside a transaction use that caller's database view without
warming shared caches. Post-commit publication reloads the authoritative row,
not an earlier writer's snapshot. Cold refills and invalidations share a local
per-object lock. Normal cache hits and unrelated objects remain independent;
dead owners release their lock, and reentrant use does not release it early.
Local warning HTML invalidation also waits for commit. Cache failures return
usable database results where possible and retain bounded diagnostics.

The accompanying tests cover real SQL rollback, nested and current/legacy APIs,
Multi failure, delayed snapshots, a gated reader/writer race, deletion, warnings,
cache failures, malformed entries, identifier changes and killed lock owners.
Qualification evidence must retain completed outcomes and original-owner
comparison failures, not just test filenames or compilation.

This is deliberately not a distributed Cachex lock. Actor/relationship cache
owners, Worlds/place projections, replica notification and cross-node cache
coherence still require comparison and qualification. The complete release
still requires consolidated BE/FE tests, strict lint/builds, dependency/security
review, both-node deployment and the authenticated/anonymous browser soaks.

## Scoped qualification

All65 cases passed: 19 new object contracts, 12 repository commit contracts,
six cache-lock contracts, and28 retained object/repository cases. The original
object implementation demonstrably published an uncommitted value and left a
stale refilled value; both behavioral controls fail against that source.
The patched owners pass warning-as-error compilation and scoped formatting.

The first patched run passed64/65. Its remaining test used `Multi.error`, which
rejects the Multi before earlier operations execute. Replacing that fixture with
a failing executed `Multi.run` proved discard of an actually queued effect; the
complete corrected65-case run passed. No runtime rule was disabled.

The private database was independently verified stopped after both runs. No
production content or application rollout was performed. The callback journal
is not durable: publisher death after SQL commit, cross-node invalidation and
the remaining cache owners still require stronger repair/qualification before
claiming universal cache coherence or completion of the whole peer comparison.

<!-- End of UPSTREAM_MATRIX_NATIVE_OBJECT_CACHE_COMMIT_BOUNDARIES_2026-10-07.md -->
