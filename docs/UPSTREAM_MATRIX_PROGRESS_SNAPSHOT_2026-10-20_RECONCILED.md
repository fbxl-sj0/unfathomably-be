# Federation matrix progress snapshot

Date: 2026-10-20

This snapshot separates project-head reviews from historical commit indexing.
Those are different queues and must not be added together as though they were
one completion percentage.

## Current-head project lanes

- Behavior lanes: 52 total, including 51 source-backed projects and one
  FediGroups behavior-only lane.
- An initial registry-based lookup returned current heads for 33 of 50
  historical GitHub catalog rows; 17 rows returned HTTP 404 because their
  repository or branch mapping is stale or incorrect. This is not evidence
  that those projects lack newer commits. Nine of the 17 are now refreshed
  through their canonical forges with full SHAs recorded in
  `UPSTREAM_MATRIX_HEAD_CROSSWALK_2026-10-20.md`; eight have not yet been
  refreshed in this pass. Existing correction notes may already resolve some
  of those eight, so this is not a remaining-unresolved count. Funkwhale's
  official GitLab and microblog.pub's official SourceHut head were outside
  that query.
- Current-head patch-review receipts have not been joined by canonical
  repository and full commit SHA. Older lane totals such as 18 complete, two
  partial, and 31 untouched are superseded and must not be reported as the
  current unique count.
- There is therefore no verified current-head completion percentage yet. The
  next measurable milestone is to resolve the 17 GitHub aliases and two
  non-GitHub heads, then deduplicate receipts against all 52 source-backed
  identities.

## Historical commit index

- The 2026-10-01 through 2026-10-20 CSV contains 1,412 distinct project/SHA
  identities across 33 projects.
- The structural audit found no duplicate identities, missing identity fields,
  blank recorded dispositions, or disposition conflicts.
- Eight entries match the patch-review reference index. The remaining 1,404
  entries are not linked to a specific patch-review receipt. Their actual
  substantive-review status is unknown, so they are a separate reconciliation
  queue, not 1,404 confirmed open reviews.

## Other unreconciled queues

- Mastodon's Oct 13-20 snapshot has conflicting counts: 7 of 103 versus 14 of
  103 fully dispositioned.
- The Mastodon 2025 snapshot lists 113 of 119 commits as open.
- The API/UI audit snapshot lists 206 candidates, but that list is stale and
  unvalidated.
- PeerTube's last receipt records 19 substantive and 13 translation-only
  changes dispositioned.
- These snapshots overlap and are not additive to the 33 current-head lanes.

## Ordered remaining work

1. Join the remaining eight not-yet-refreshed historical GitHub-query failures
   to canonical-source correction notes and current-head receipts; then query
   only identities still lacking a current official head. Do not equate this
   eight-row working slice with eight unresolved projects.
2. Resolve Funkwhale on its official GitLab and microblog.pub on SourceHut, and
   reconcile the one-row mismatch between the source catalog and behavior
   lanes.
3. Join current-head receipts to the 52 source-backed identities using
   canonical repository URL and full SHA; only then publish complete, partial,
   and unreviewed lane counts.
4. Review each current head still lacking a receipt once, recording the exact
   SHA, source evidence, disposition, and any code change.
5. Join the 1,404 unlinked historical identities to receipts by project and
   full SHA, then review only identities proven to be uncovered. The 1,404
   are currently unlinked, not confirmed open.
6. Reconcile the conflicting Mastodon seven-day and stale API/UI snapshots;
   keep them separate from current heads and the historical corpus until exact
   identity joins are complete.

## Current-head implementation: ActivityPods avatar compression

ActivityPods head `447325b127c7325b0be1d0a9dbc2783ca0c436e9` compresses profile
images before upload. The FE applies its existing avatar limits to group
creation and editing. A payload wiring defect in the create hook was found
during follow-up and fixed: the prepared avatar now occupies the request body,
not an ignored Axios config field. Focused qualification is pending; this does
not by itself close the ActivityPods current-head lane.

## Lemmy vote-settings review

Commit `f4ad406226c27ed16bcd98c9b6408934c9f00f00` (2026-10-20) adds independent
community policies for post/comment upvotes and downvotes: `All`, `Local`,
`Subscribed`, and `Disable`. Lemmy persists them per community, exposes them in
community create/edit APIs, round-trips them on ActivityPub Group objects, and
checks them on both local and federated votes. Rejected votes also remove any
previous vote on that item.

The change identifies a real interoperability gap, but it is not a safe
field-only backport. Unfathomably currently stores moderator-only posting as a
group property and has no per-group vote-policy editor or persistence. A
complete implementation needs validated create/edit controls, durable policy
fields, ActivityPub round-tripping, accepted-membership checks, and tests for
both post and comment votes. Downvote semantics also need an explicit mapping
because the local interaction path is centered on ActivityPub `Like`.
No incomplete vote-policy behavior was added in this review.
