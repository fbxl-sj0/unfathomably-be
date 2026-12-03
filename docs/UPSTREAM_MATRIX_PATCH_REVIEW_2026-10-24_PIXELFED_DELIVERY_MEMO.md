# Pixelfed delivery-failure cache coherence follow-up

Review date: 2026-10-24

## Upstream change

Pixelfed PR [#7483](https://github.com/pixelfed/pixelfed/pull/7483), included
in [PR #7451](https://github.com/pixelfed/pixelfed/pull/7451), addresses a
per-process memo that can outlive another worker's database update. A host can
be marked reachable while one worker still has a stale cached snapshot of its
delivery-failure state; recording success against that stale snapshot then
fails to reset the authoritative counter. Pixelfed flushes its memo before
reloading the flagged-host set and adds a regression that simulates the second
worker changing the database and shared cache while the first worker retains
its process-local memo.

## Unfathomably disposition

This is distinct from cancelling a queued reachability probe when a host becomes
reachable. It concerns whether a successful delivery clears persistent
failure state despite stale process-local state, especially across the two
active-active BE nodes.

Disposition: `verification_required`. Inspect the local delivery-failure and
reachability state owners, identify process-local and shared cache layers, and
prove a successful delivery clears the database-backed failure state after
another worker changes it. Add a cross-process or deterministic stale-cache
regression before changing cache invalidation. No local defect or fix is
claimed in this receipt.

The current-head CSV was not modified. No source files, changelogs, builds,
tests, or deployments were changed by this review.
