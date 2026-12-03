# Upstream matrix progress: batch 11

Updated: 2026-10-20

This snapshot supersedes the pre-batch queue counts for the work completed
today. Counts below describe different ledgers and overlap; they are not
additive defect totals.

## Completed in this batch

- Dispositioned one exact microblog.pub retry hotfix commit. Its `>=` retry
  exhaustion check is already present in Unfathomably's custom remote-fetch
  terminal path; no direct source port was justified.
- Reviewed four Fedify patch commits: two concerning replayable JSON-LD context
  snapshots, and two rejecting non-object WebFinger JSON bodies.
- Closed the two targeted Fedify inbox-context checks with no direct port:
  Unfathomably's Data Integrity Proof verification uses JCS and does not
  dereference remote JSON-LD contexts.
- Confirmed WebFinger already rejects decoded non-map JSON values. Added
  regression cases for top-level arrays and `null` in
  `test/pleroma/web/web_finger_test.exs` and recorded the coverage in the BE
  changelog.
- `mix format --check-formatted test/pleroma/web/web_finger_test.exs` passed.

No production behavior changed and no deployment was warranted. The focused
ExUnit test has not run: this Windows checkout previously failed before ExUnit
in the `majic` dependency because `arpa/inet.h` is unavailable, and no WSL
distribution or local container runner is configured here.

## Remaining work, quantified by ledger

| Queue | Current count or discrepancy | What remains |
| --- | ---: | --- |
| Matrix behavior lanes | 52 total: 51 source-backed, 1 behavior-only (FediGroups) | Scope is inventoried. Owncast is closed and was not revisited. |
| Current source-head joins | 51 of 51 source-backed lanes have current head references | Join each patch-review receipt to canonical repository URL plus full commit SHA before reporting reviewed-current-head coverage. |
| Historical commit corpus | 1,412 rows; 8 match the partial reference index; 1,404 do not | Resolve identities and date-range disagreement. These are index misses, not confirmed unreviewed defects. |
| Mastodon 2025 audit | 113 of 119 entries previously marked open | Reconcile evidence and dispositions for the six not marked open, then verify the remaining review state. |
| Mastodon rolling 7-day audit | 110 commits from the exact API query versus 103 in the checkpoint; progress is recorded as both 7/103 and 14/103 | One SHA-level reconciliation. No completion fraction is reliable until the commit sets are joined. |
| Fedify rolling 7-day audit | 15 commit records found; 4 behavior-bearing patches reviewed in this batch | Triage the other 11 records. Merge, documentation, and sync commits must be classified, not counted as defects. The two queued context checks are closed. |
| API/UI candidate list | 206 stale candidates | Revalidate against current source and runtime behavior; none are confirmed defects merely by appearing in this list. |
| PeerTube | 32 dispositions recorded: 19 substantive, 13 translation-only | Dispositioned; no additional work is indicated by this ledger. |

## Next order

1. Build the canonical URL plus full-SHA receipt join for the 51 current
   source-backed heads; this unlocks a defensible current-head coverage count.
2. Reconcile the Mastodon 110-versus-103 rolling-window sets and the conflicting
   7/103 versus 14/103 progress records by SHA.
3. Triage the remaining 11 Fedify commit records in the same rolling window.
4. Resolve the 1,404 historical reference-index misses without treating them
   as defects until each record is identified.
5. Revalidate the 206 API/UI candidates against current behavior.

There is no honest single percentage for the whole matrix while source-head
receipts and historical rows are not joined. The concrete completed work in
this batch is five source-commit dispositions and one new regression test; the
focused runtime test remains unqualified.
