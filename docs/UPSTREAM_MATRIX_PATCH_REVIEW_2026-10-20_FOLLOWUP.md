# Upstream matrix patch review follow-up - 2026-10-20

## Newly dispositioned patches

- microblog.pub `9c8693ea555d6363c8e56798df640489fa6b4f44`: changes retry-limit
  checks from equality to greater-than-or-equal in incoming and outgoing
  workers. No port is needed: our workers use Oban `max_attempts`, and the
  custom remote-fetch transport guard already uses `job.attempt >=
  job.max_attempts`.
- Lemmy `9443712581fffaa36dc022d57382f05cf13b01aa`, “Change more activity
  types to accept both id or embed”: reviewed the 25-file protocol change
  across UndoVote, UndoDelete, UndoBlock, UndoLock, UndoFollow, RejectFollow,
  AcceptFollow, and ResolveReport, plus community-outbox handling. No safe
  runtime port is indicated. Our generic ActivityPub validators accept embedded
  objects and URI references when the referenced activity is already stored;
  outgoing Undo preparation expands a locally stored activity ID back to its
  canonical embedded activity. Lemmy additionally fetches an unknown activity
  URI during dereferencing. We do not add arbitrary remote fetches inside the
  inbox transaction. In particular, an unknown Block ID cannot authorize
  removing a relationship without its actor and target being established.

## Work remaining, not an additive total

- Federation behavior inventory: 52 lanes, including 51 source-backed lanes
  and the behavior-only FediGroups lane.
- Current-head refresh: the prior checkpoint had 28/52 refreshed and 24 due.
  The microblog.pub patch identity is now resolved from its immutable mirror
  SHA, but the 24-head freshness queue is not claimed complete.
- Historical commit corpus: 1,412 unique repository/SHA rows across 33
  projects. The dispositions exist, but the SHA-to-patch-receipt join remains
  incomplete; 1,404 entries absent from the reference index are not assumed to
  be unreviewed or reviewed.
- Mastodon 2026 receipts: prior notes conflict at 7/103 versus 14/103, with
  six later SHA receipts still to reconcile.
- Mastodon 2025 queue: 113/119 were still open in the last recorded snapshot.
- Native API/UI queue: 206 stale candidates were still open in the last
  recorded snapshot.
- These queues overlap and must not be added together or converted into one
  misleading completion percentage.

## Qualification state

- This pass closed two exact patch dispositions and made no product-source
  change because the applicable behavior is already present or the additional
  network fetch would weaken the transaction and trust boundary.
- The pending ML-DSA-44 implementation remains unqualified. The direct OTP
  crypto smoke did not reach the crypto call because Windows launcher argument
  handling failed; it is not recorded as a pass or product defect.
- No build, full test suite, FE/BE synchronization, or deployment was completed
  in this pass.

## Next work

1. Refresh the 24 previously due lane heads and record repository/SHA receipts.
2. Reconcile the conflicting Mastodon 2026 review counts by joining exact SHAs
   to existing patch-review evidence.
3. Continue the Mastodon 2025 and Native API/UI queues as separate workstreams.
4. Qualify or revise the pending backend and frontend source candidates before
   synchronization or deployment.
