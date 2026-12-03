# Native following target dependencies

The retained Pixelfed cache-invalidation comparison includes native following
projections, not only object/profile caches. Pixelfed's reviewed primary remains
`c32642e686d1f6765bccb650d687d1c2b8a6a5c4`. This is an additional native owner
comparison, not another newly reviewed primary commit.

## Why an address list is insufficient

`User.following/1` returns collection addresses, while physical account deletion
and its durable retry job retain the actor's ActivityPub URI. These are different
identifiers. Clearing block/mute/friend projections did not clear a follower's
cached collection address. An actor profile refresh could also change that
address without invalidating other accounts' following caches.

The internal following entry now keeps `addresses` and `actor_ap_ids` together
under the existing finite TTL. The public helper still returns only addresses.
Dependency capture precedes the address query: a deletion between the queries
can leave an extra dependency, but cannot leave an untracked stale address.
Dormant actors remain dependencies even when the current address query excludes
them, so a later canonical-origin refresh can invalidate the cached projection.

## Boundaries and maintenance

Cold following fills use the same node-local target-membership barrier as
physical relationship cleanup, before taking the source account lock. Cleanup
streams both namespaces in fifty-key pages and removes only affected entries.
Legacy address-only entries cannot establish their dependencies; reads migrate
them, and target sweeps conservatively retire them. Failed scans/evictions still
reach the existing deletion worker, including after its SQL row has disappeared.

Target AP URI and collection-address changes invalidate dependent projections
after the outer commit. Ordinary profile/counter updates do not scan other
accounts. Transaction-local reads do not publish dependency metadata or dirty
addresses, and rollback preserves the committed shared projection.

This does not claim distributed cache coherence or durable profile-eviction
delivery. HA, process-death recovery, Worlds/place owners, the consolidated
release/dependency/vendor-security/matrix gates and the authorized browser soaks
remain open. No production content or relationship is created by qualification.

<!-- end of UPSTREAM_MATRIX_NATIVE_FOLLOWING_TARGET_DEPENDENCIES_2026-10-07.md -->
