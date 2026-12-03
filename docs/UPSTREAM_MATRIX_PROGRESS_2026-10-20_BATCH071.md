# Upstream matrix progress - 2026-10-20, batch 071

## Scope and accountable counts

- The execution matrix contains 52 behavior lanes: 51 source-backed lanes and
  the behavior-only FediGroups lane.
- Owncast remains closed by explicit user direction and is excluded from this
  queue. It was not rechecked.
- The latest-head lookup record contained 50 concrete source results. This
  continuation confirmed microblog.pub's official SourceHut `v2` feed and head
  `9c8693ea555d6363c8e56798df640489fa6b4f44`. All 51 source-backed lanes now
  have a source/head reference when the existing Owncast receipt is retained
  without rechecking. The microblog.pub patch is still inaccessible, and head
  discovery is not patch review.
- The unique current-head lane disposition count is not reconciled. The last
  historical baseline was 4/51 complete; a later 20/51 count was explicitly
  withdrawn because receipt identities had not been joined. Neither number is
  presented as current.
- The Sep 22-30 ledger contains 1,412 distinct repository/SHA identities
  across 33 source streams, with zero duplicate identity rows. Only eight
  identities currently match the partial review-reference index. The other
  1,404 are missing index matches, not presumed unreviewed commits.
- Mastodon's Oct 13-20 window contains 103 commits. Its last reconciled count
  was seven fully reviewed, one partial, and 95 untouched. Later SHA-level
  reviews have not been joined to that baseline, so 95 is not reported as the
  present remainder.
- The separate Mastodon 2025 slice has 119 screened subjects and 113 without
  patch-level review in its last recorded count.
- PeerTube's seven-day substantive slice is fully dispositioned: 19/19;
  13 translation-only commits are tracked separately.
- The 206 API/UI entries are stale candidates, not 206 confirmed defects.
  Current unique remaining commit and defect totals are unknown until their
  overlapping receipts are normalized by repository and full SHA.

## Completed review in this batch

Reviewed Mastodon commit
`17a3b279e49b1adc85c7fdce5855037943959069` through the official GitHub commit
API. Mastodon replaces four per-status existence queries for favourite,
reblog, mute, and bookmark state with one SQL statement containing correlated
`EXISTS` expressions.

Unfathomably does not use that same four-query rendering path: favourite and
reblog state are derived from cached ActivityPub object data, bookmark state
uses the preloaded bookmark association where available, and relationship
state is assembled through the existing relationship preload. A direct copy
would not remove the same four queries and could bypass these established
caches. No source change is justified by this commit.

## Material implementation tracked separately

The current GoToSocial-inspired search batch adds `relation:following` and
`relation:followers` filters to backend search parsing, database filtering,
Meilisearch fallback routing, and API operation documentation. This is source
implementation, not a completed matrix lane; it remains unqualified until its
focused tests and lint run.

## Next work, in order

1. Join the 1,412 commit identities to review references by repository and full
   SHA, preserving separate screened, patch-reviewed, partial, and untouched
   states. Report exact open totals only after that join.
2. Reconcile newer Mastodon Oct 13-20 SHA receipts against the seven-commit
   baseline, then continue the genuinely untouched rows.
3. Continue the separate Mastodon 2025 queue from its 113-item recorded
   remainder; establish its complete history boundary before reporting a
   percentage.
4. Retrieve the microblog.pub patch through an official SourceHut endpoint,
   then resolve the inaccessible Hubzilla diff and Funkwhale history; do not
   substitute mirrors or count access failures as zero commits.
5. Revalidate the 206 API/UI candidates against current behavior before
   counting any as actionable defects.
6. Reconcile all source-head review receipts by lane and exact commit SHA; do
   not use the withdrawn 20/51 tally or the older 4/51 baseline as current.

The GoToSocial-inspired relation-search regression cases were subsequently
added. A focused Mix attempt reached `majic` after using a temporary short-path
mapping, then stopped because the Windows C toolchain lacks `arpa/inet.h`.
ExUnit did not run; no test pass, build, or deployment is claimed.
