# Upstream Matrix Patch Review - 2026-10-19 - Batch 38

## Bonfire `activity_pub` actor restoration

Reviewed commit `c1d699410eb23c47d450ac3e70488184571ef7ed` in
`bonfire-networks/activity_pub` against the canonical Unfathomably BE.

The upstream change adds an `Undo{Delete}` path for restored actors. It fetches
the actor from its origin and accepts only supported actor types, asks the
adapter to remove the actor tombstone, then refreshes actor data. The tombstone
removal and cache invalidation are necessary in Bonfire because its object
lookup can return a stored tombstone before consulting the restored adapter
actor. The commit also adds an explicit `undelete` operation that sends an Undo
of the latest Delete to the original audience.

## Local comparison

`Pleroma.Web.ActivityPub.SpecializedSideEffects` already recognizes the narrow
remote-actor case: the Undo must reference a stored Delete by the same actor,
the Delete target must equal that actor, and the cached account must be remote
and inactive. It then queues `Pleroma.Workers.UserRefreshWorker`; the worker
uses the ordinary `User.fetch_by_ap_id/1` actor-fetch path. Existing tests cover
actor-versus-post Delete filtering and confirm that the Undo alone does not
immediately reactivate the account.

The current tests do not exercise the queued fetch through to a successful
restoration. This is therefore partial behavioral parity, not proof that the
cached account becomes active again. Unfathomably represents remote deletion
through the account `is_active` state, which is also used by local activation
and moderation controls. Setting that state to active solely because a remote
Undo arrived could undo a local moderation decision. Bonfire's separate actor
tombstone and adapter restoration boundary does not map directly onto that
shared Pleroma account flag.

## Disposition

No runtime change is made in this batch. The existing guarded refresh remains
safer than unconditional reactivation. A complete restoration feature needs
explicit provenance distinguishing remote Delete deactivation from local
moderation, followed by a fresh, identity-checked origin fetch and a worker-level
regression test that proves the same cached identity is restored without
reactivating locally disabled accounts.

## Evidence

- Upstream commit and patch: https://github.com/bonfire-networks/activity_pub/commit/c1d699410eb23c47d450ac3e70488184571ef7ed
- Local guarded side effects: `lib/pleroma/web/activity_pub/specialized_side_effects.ex`
- Local worker fetch path: `lib/pleroma/workers/user_refresh_worker.ex`
- Local account deactivation state: `lib/pleroma/user.ex`
- Existing focused coverage: `test/pleroma/web/activity_pub/specialized_side_effects_test.exs`