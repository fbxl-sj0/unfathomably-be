# Upstream matrix audit delta: 2026-10-20

This delta records source-level dispositions added after the latest matrix
batch snapshot. Commit identity, not title, is the deduplication key. The
snapshot totals are intentionally not changed here because its seven completed
Mastodon rows have not yet been joined against these SHAs.

## Newly examined Mastodon commits

| Commit | Result | Local evidence |
| --- | --- | --- |
| `ee95264639c27a2476edbcb05ee3acee3ffab26f` | Already covered; no patch needed. | The global Explore page mounts the shared search-results component for a non-empty query. That component renders status results only when the result set is non-empty, and `src/features/compose/components/search-results.test.tsx` explicitly asserts that `post-1` renders. This is the behavior fixed by Mastodon PR [#41151](https://github.com/mastodon/mastodon/pull/41151). |
| `043b0cca5689467626c07d3da2b2a5866d862f21` | Already covered; no patch needed. | Although titled as a hashtag-click fix, the merged diff changes menu click-event handling so shift-click quick-boost does not open the menu. The FE dropdown stops propagation before invoking its shift-click action, and `src/components/status-action-policy.test.tsx` covers shift-click repost behavior. See [#41189](https://github.com/mastodon/mastodon/pull/41189). |
| `3c3a10047c24ca733409a5dc18dd1d998c574fdd` | Not applicable; no equivalent scheduled workflow. | Mastodon advances a Redis cursor past the last pending account notified to staff. No pending-account notification scheduler exists under the BE `lib/` tree, so copying this cursor logic would create unused machinery. See [#41099](https://github.com/mastodon/mastodon/pull/41099). |

These are three reviewed SHAs, not yet three additional completions in the
aggregate: the baseline completion list must be SHA-joined before its counts
are revised.

## Remaining quantified work

The latest `UPSTREAM_MATRIX_AUDIT_BATCH_2026-10-20.md` snapshot reports 52
execution lanes (51 source-backed plus behavior-only FediGroups), with 4 of 51
source lanes complete and 47 incomplete at that reconciliation point. Source
head refresh was 36 of 52, leaving 16 to refresh. These counts are from that
snapshot and may be advanced only by reconciling later receipts by source and
commit identity.

The same snapshot reports the following review queues:

- Mastodon, 2026-10-13 through 2026-10-20: 103 commits; 7 fully dispositioned,
  1 partial, 95 untouched, and 96 not fully closed. The three SHAs above need
  to be deduplicated against the seven before changing these figures.
- Mastodon 2025: 119 commits, 6 patch-reviewed, 113 open.
- Cross-project 2026-09-22 through 2026-09-30 corpus: 1,412 rows across 33
  streams; row-level disposition totals are not yet established.
- PeerTube seven-day substantive slice: 19 of 19 dispositioned; 13
  translation-only rows are tracked separately.
- The API/UI revalidation view is summarized as 206 open/revalidation rows in
  the same 1,412-row window CSV. This is not an additive queue or a confirmed
  defect count; reconcile it by exact row identity and evidence.

Mastodon `17a3b279e49b1adc85c7fdce5855037943959069` combines several
per-status interaction `EXISTS` checks into one SQL statement in
`StatusCacheHydrator`. The local renderer uses a different data path: favourite
state comes from the cached object's `likes`, timeline query paths preload
bookmark and thread-mute state, mute relationships are supplied through the
render context, and pin state comes from the already-loaded user's pin map.
This comparison found no safe duplicate query to replace with Mastodon's SQL
statement. No runtime patch was selected. Query telemetry on any path that
still calls the bookmark or reblog lookup per status would be the evidence
needed for a separate, targeted optimization.

Open pull request #41101 is not treated as a merged commit or an implementation
candidate in this delta.

## Mastodon any[] hashtag cursor review

Commit `9d7ab532917765467208d3dd9768fe2c70c9f4ea` pushes `max_id`, `since_id`,
and `min_id` bounds into the `statuses_tags` relation for `any[]` tag feeds,
avoiding traversal of tag matches outside the requested page.

The local path is not mechanically equivalent: client pagination is keyed by
`Activity.id`, while hashtag membership is keyed by `Object.id`, and the local
query filters activities through an object-ID subquery. A late Create can point
to an older object, so applying the activity cursor directly to the object-tag
relation can omit or repeat results. No direct patch was selected. A query-plan
or benchmark review is still needed before considering an activity-aware
prefilter.

## Focused qualification update - 2026-10-20

- Mastodon nullable attachment metadata commit `5204e8ab940f870dbf13863ee92c48febfc4eedb` is already handled by FE schema normalization. `src/schemas/attachment.test.ts` passed 14/14, including null metadata coverage; no duplicate guard was added.
- The media-hotkey no-attachment path is already guarded in the status, pure-status, and thread renderers. `src/components/status-keyboard-workflow.test.tsx` passed 28/28 and covers the no-viewer case.
- The unsaved-composer navigation case is handled by durable local drafts and a failure-only browser warning. `src/features/compose/editor/draft-lifecycle.test.tsx` passed 7/7; no routine navigation prompt was added.
- Mastodon `16524aaba202d60c63419d81175ab4a9cf30ac0e` narrows values in its v2 admin-report notification renderer. The FE has no matching renderer, so no direct UI patch was selected.
- Mastodon `8b6f338d5e3df03d05e5ad1797ca8fb553747b85` removes an obsolete private-key column after keypairs became the active key store. Pleroma's `User.keys` remains the live signing source, so column removal is not portable and no key storage change was made.
- The 68-file moderation synchronization patch remains partial. Its policy model does not map to current MRF/domain-block storage, and the inspected upstream retraction path has undefined/misspelled references; no automation was ported.
- These are focused dispositions and test receipts only. Global matrix/Mastodon totals remain pending exact repository/SHA reconciliation.
