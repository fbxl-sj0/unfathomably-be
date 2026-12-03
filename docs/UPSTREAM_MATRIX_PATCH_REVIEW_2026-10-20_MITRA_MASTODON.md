# Matrix patch-review delta, 2026-10-20

## Scope and counts

- The latest behavior matrix snapshot contains 52 lanes: 51 source-backed and
  one behavior-only lane. The prior source-head refresh count was 36/52, with
  16 pending. Mitra's active Codeberg head is now confirmed at
  `10c06f787a4ebe5574985d8c09c76fd3b0221941`; keep the aggregate at 36/52
  until the head-to-lane identity join is recorded, rather than assume this
  corrects one of the pending slots.
- The Oct 13-20 Mastodon slice contains 103 commits. The prior ledger recorded
  7 fully patch-reviewed, 1 partial, and 95 untouched. This pass fully
  reviewed `f65db5bf245d7914f489f9af4336ef01d009f6f6` and
  `f6c74a2a71c78627d8e8a1fc050968ce1e885a98`; join these SHAs against the
  earlier seven before changing the aggregate completion count.
- The separate 2025 Mastodon screen remains 119 subjects, 6 patch-reviewed,+  and 113 open. It is not additive to the seven-day slice.
- The 1,412-row API/UI inventory still has 206 stale, unreconciled open owners.
  It overlaps the source-commit inventories and must not be summed with them.
- Hubzilla has one inaccessible source diff; Funkwhale's current commit count
  remains unknown while its endpoint is blocked by Anubis.

## Reviewed and dispositioned

- Mitra's current head, `10c06f787a4ebe5574985d8c09c76fd3b0221941`
  (2026-10-16), changes NodeInfo `software.name` to `mastodon` only for a
  Gitea User-Agent because Forgejo's validator rejects `mitra`. Do not port
  this identity spoof: User-Agent is not a capability proof, and advertising a
  false implementation can select incompatible behavior.
- Mitra's seven-day window contains four commits: the NodeInfo code change and
  three funding/readme metadata changes. The three metadata commits were
  subject-screened; the NodeInfo change was patch-reviewed. The older
  `b80bc3a00ebe49e22e9ca5677028409dd92fcfa1` FEP-1b12 affiliation change is
  outside that window. It imports moderator identities into Mitra's affiliation
  model, whereas Unfathomably's remote-group refresh intentionally stores only
  the authenticated collection count. Importing remote actor IDs as local
  memberships would be a different feature with authority and UI requirements,
  so it is not a safe mechanical port.
- Mastodon `f65db5bf245d7914f489f9af4336ef01d009f6f6` centralizes strong
  parameter filtering for home timeline cursors. Unfathomably already passes
  the complete validated params into `ActivityPub.fetch_activities/1`, and the
  shared paginator handles both `since_id` and `min_id`. Existing controller
  coverage tested adjacent `min_id` pages but not the home `since_id` route;
  this pass adds that regression test.
- Mastodon `f6c74a2a71c78627d8e8a1fc050968ce1e885a98` adjusts the account
  timeline's `exclude_direct` filter. The backend has no `exclude_direct`
  implementation or equivalent request parameter, so there is no direct
  behavior to port from this commit.
- Mitra's Oct 12 post-count migration (`41abffc6f5fa11f1598026530d652f89e6d372c7`)
  is outside the seven-day window and remains un-dispositioned against our
  account-count invariants; do not infer a local defect from the commit title.

## Qualification and delivery

- The new `since_id` regression has not been run. The canonical Windows BE
  test toolchain previously failed before ExUnit because the `:majic` native
  dependency could not link against the available Erlang `ei.lib`; do not count
  this addition as qualified until a suitable Linux runner executes it.
- No FE source changed and no live node was modified in this batch.
