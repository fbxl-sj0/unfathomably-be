# Matrix source review: microblog.pub retry hotfix

Review date: 2026-10-20

## Reviewed change

- Project: microblog.pub
- Commit: [`9c8693ea555d6363c8e56798df640489fa6b4f44`](https://git.sr.ht/~tsileo/microblog.pub/commit/9c8693ea555d6363c8e56798df640489fa6b4f44)
- Subject: `Quick hotfix for retries`
- Scope: incoming and outgoing activity retry exhaustion
- Retrieval: exact commit fetched through SourceHut's official Git upload-pack using a depth-2 fetch; no full history clone was made.

## Disposition

The change replaces equality with an upper-bound check when deciding whether
the retry limit has been exhausted. This makes retry termination robust if a
persisted or otherwise unexpected counter is already greater than the limit.

Unfathomably's analogous custom remote-fetch terminal path already checks
`job.attempt >= job.max_attempts` before cancelling exhausted transport retries
in `lib/pleroma/workers/remote_fetcher_worker.ex`. The surrounding code keeps
DNS failures in the bounded retry window and classifies terminal outcomes
separately. The upstream change therefore requires no source port in this
path. The activity-delivery retry implementation has different ownership and
state semantics, so this disposition does not claim that every delivery path
is behaviorally identical or fully audited by this commit.

Result: reviewed; no direct code change warranted; no test or deployment was
needed for this documentation-only audit receipt.

## Remaining matrix work, from the reconciled 2026-10-20 queue

| Work queue | Count / current evidence | Meaning |
| --- | ---: | --- |
| Behavior lanes | 52 total: 51 source-backed, 1 behavior-only (FediGroups) | Scope inventory, not a commit-review count. |
| Current source heads | 51 of 51 source-backed lanes have a head reference | Head discovery is complete; patch-review receipts are not yet joined to all heads by canonical URL and full SHA, so reviewed-current-head coverage is not countable yet. |
| Historical commit corpus | 1,412 rows; 8 match the partial review-reference index; 1,404 do not match | Identity/index reconciliation candidates, not 1,404 confirmed defects or proven-unreviewed commits. The recorded date ranges also conflict and need reconciliation. |
| Mastodon 2025 | 113 of 119 previously marked open | Reconcile the six dispositions and their evidence before treating the remainder as open work. |
| Mastodon rolling seven-day window | API query returned 110 commits; checkpoint says 103, with progress recorded as both 7/103 and 14/103 | One SHA-level reconciliation task; do not choose either completion count without matching commit IDs. |
| Fedify | 2 targeted checks pending | Review the exact current-source changes and compare with existing capabilities before porting. |
| API/UI candidate list | 206 stale candidates | Revalidate against current source and runtime behavior; candidates are not confirmed defects. |
| PeerTube | 32 dispositions recorded (19 substantive, 13 translation-only) | Prior review is dispositioned; not new open implementation work. |
| microblog.pub retry hotfix | 1 exact commit reviewed in this receipt | Closed with no direct port because the analogous retry-limit guard is already `>=`. |

These queues measure different things and overlap. They must not be summed into
a single number of remaining defects. The next efficient step is SHA-based
receipt reconciliation, followed by the two Fedify checks and the Mastodon
window reconciliation. Historical corpus joins and the 206 API/UI candidates
remain separate cleanup queues.
