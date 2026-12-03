# Pixelfed deletion pagination follow-up

Review date: 2026-10-24

## Upstream change

Pixelfed commit [`fbd5726`](https://github.com/pixelfed/pixelfed/commit/fbd5726), included in PR [#7451](https://github.com/pixelfed/pixelfed/pull/7451), replaces offset-based `chunk()` with ID-keyset `chunkById()` in local-account and remote-profile deletion pipelines. The delete jobs remove or soft-delete rows while paging them, so the live result set shrinks and OFFSET pagination can skip rows. The added regression uses more than one batch and proves that statuses from both deletion paths, plus notifications matched by either recipient or actor, are all removed.

The notification query groups `profile_id = target OR actor_id = target` before keyset paging. That grouping matters: the generated ID cursor condition must constrain the complete OR predicate, not just its final branch.

## Unfathomably disposition

This is directly applicable to self-repair and deletion correctness. Review the
local account-deletion worker, remote-actor deletion worker, and any janitor
cleanup that mutates the rows it is paging. Replace offset pagination only
where callbacks can shrink the selected set or where concurrent mutations make
offsets unstable; retain the existing ordering and batch bound. For grouped
predicates, ensure the keyset condition applies to the whole predicate.

Disposition: `verification_required`; local parity has not been established in
this pass, so no local defect or source fix is claimed. The required regression
should create more than one batch of statuses and notifications, exercise both
branches of any `OR` cleanup, run deletion, and assert that no matching live
rows remain. Keep this separate from Pixelfed's account-pinned visibility fix:
the two changes have different correctness and privacy contracts.

The current-head CSV was not modified. No source files, changelogs, builds,
tests, or deployments were changed by this review.
