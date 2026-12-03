# Upstream Matrix Workload Snapshot

Snapshot date: 2026-10-20

This note separates measured queues that overlap. Their counts must not be
added into a single remaining-work total until the underlying commit and lane
receipts have been deduplicated.

## Measured inventory

| Queue | Count | Meaning |
| --- | ---: | --- |
| Behavior matrix | 52 lanes | 51 repository-backed lanes and one behavior-only FediGroups lane. This is scope, not completion. |
| Source/head references | 51 of 51 source-backed lanes | The 50 recorded heads plus microblog.pub's official SourceHut `v2` head now cover the source-backed lanes; Owncast's existing closed receipt was retained without rechecking. This is discovery, not patch-review completion. |
| Commit ledger, 2026-09-22 through 2026-09-30 | 1,412 rows across 33 project/branch streams | Gross ledger size. The unique open-row total has not been reconciled. |
| Mastodon, 2026-10-13 through 2026-10-20 | 96 not fully closed | 103 commits: 7 fully reviewed, 1 partial, 95 untouched. |
| Mastodon, 2025 screen | 113 commits pending | Separate screen: 119 commits, 6 reviewed. Keep separate from the 2026 slice. |
| API/UI inventory | 206 previously marked open | Stale and not revalidated; likely overlaps commit and behavior-matrix work. |
| PeerTube, current seven-day slice | 0 substantive dispositions pending | 19 substantive commits dispositioned; 13 translation-only commits screened separately. This does not close every PeerTube behavior lane. |
| Hubzilla, 2026-10-13 through 2026-10-20 | 1 code diff unresolved | 12 commits: 8 code diffs reviewed, one code diff still inaccessible, two merges, one changelog-only commit. |

Funkwhale's official GitLab endpoint remains blocked by Anubis challenge HTML in
the available API path. Its commit count is unknown, not zero. The Hubzilla
unresolved diff is likewise an access limitation, not a negative review.

## Streams source refresh

Official repository: <https://codeberg.org/streams/streams>

- The repository API reports `release` as the default branch and an
  `updated_at` timestamp of 2026-08-23.
- The first 50 commit records returned by the default-branch history endpoint
  run from 2026-08-14 back to 2026-02-14. The endpoint ignored the supplied
  `since`/`until` query parameters, so this does not establish a precise
  seven-day commit count.
- Fully inspected `cde71321d9d7e8c37a333286a5aefa5300773d21` ([diff](https://codeberg.org/streams/streams/commit/cde71321d9d7e8c37a333286a5aefa5300773d21.diff)). It changes recursive ActivityStreams string escaping and `ASObjectStorage` decode/encode handling. Unfathomably does not use that storage abstraction; its activity HTML rendering passes through `Pleroma.HTML.ensure_scrubbed_html`. No direct port is justified by this change.
- Inspected the Follow/Join recipient-resolution hunk in
  `5ab97beb225bc992f452a8131cb5f4d71ab191ee` ([diff](https://codeberg.org/streams/streams/commit/5ab97beb225bc992f452a8131cb5f4d71ab191ee.diff)). Streams replaces a last-path-segment channel lookup with resolution from the full actor ID. Unfathomably's corresponding Follow/Accept/Reject effects use `User.get_cached_by_ap_id/1` with the complete actor URI and validate federated group membership before applying it. The identified collision-prone lookup pattern is already avoided; no port is needed.
- One Streams commit received a full diff disposition and one received a focused hunk disposition. The Streams seven-day slice remains unquantified until history is queried through an endpoint that honors date bounds.

## Work order

1. Join the 51 source-backed head references to patch-review receipts by full
   SHA; review the microblog.pub patch when an official diff endpoint is
   accessible.
2. Finish bounded, accessible commit slices, starting with the 95 untouched
   Mastodon 2026 commits and the remaining project slices that have
   retrievable official diffs.
3. Review the separate 113-commit Mastodon 2025 queue.
4. Reconcile the 206 stale API/UI items against commit and behavior-lane
   receipts; only then calculate a unique remaining total.
5. Resolve blocked-source access through another official endpoint or record a
   durable access limitation without treating it as zero work.

Until step 4 is complete, progress should be reported as these independent
queues, not as a summed percentage or a single remaining-commit count.

## Accounting correction, 2026-10-20

Keep the following denominators separate:

- Behavior scope: 52 lanes, of which 51 are repository-backed and one is the behavior-only FediGroups lane.
- Source identity census: batch 67 records 52 mapped source repositories after the Flohmarkt mapping, plus a rejected FediGroups attribution. This is source mapping, not latest-head refresh.
- Source/head discovery: 51 of 51 source-backed lanes now have a source/head
  reference, including microblog.pub's official SourceHut `v2` RSS head. The
  exact current-head patch-review count remains unreconciled; do not infer it
  from older 36/52, 25/52, or 32/51 discovery receipts.
- Commit window: 1,412 gross rows across 33 project/repository/branch streams for the September 22-30 window. The unique-SHA and unique-open-disposition totals remain unknown; this is not the full matrix history.

Current independently measured queues remain: Mastodon 2026-10-13 through 2026-10-20 has 95 untouched and one partial out of 103 (7 fully closed); the separate Mastodon 2025 screen has 113 pending; 206 API/UI items are stale and need revalidation; the current PeerTube seven-day substantive slice has zero pending, with 13 translation-only entries screened separately; Hubzilla has one inaccessible code diff; Funkwhale's count is unknown. These queues overlap and must not be summed.

This pass additionally closed the apparent Misskey Move gap as already implemented and regression-tested; confirmed Pixelfed #7695 nested reblog accounts are covered by the nested AccountView contract; and confirmed Pixelfed #7709 uses the same canonical ActivityPub object ID already emitted by the local Like builder. BookWyrm's reviewed changes and WordPress' Gutenberg teaser summary did not yield a safe missing behavior to port. GoToSocial SHA 49d891062d746a17654f364b3b914b72bd393104 remains unmapped and unreviewed.

The focused WriteFreely public-redirect wire test remains unqualified. A temporary Q: short-path mapping got past the original path-with-spaces failure, and adding the already-installed Git Unix utilities moved compilation forward; dependency majic then failed because this Windows C toolchain lacks POSIX arpa/inet.h. ExUnit did not run. The mapping was removed. No compiler or package was installed.

## Mastodon slice progress, 2026-10-20

Six commit SHAs from the current seven-day Mastodon slice have now been diff-reviewed and matched to existing FE media/search/IME behavior; two additional substantive commits remain open for local query-plan comparison and ML-DSA HTTP-signature integration. Because the prior current-day receipt is not joined here by SHA, do not subtract six from the aggregate counts yet. The measured workload table above remains the last reconciled queue snapshot.
