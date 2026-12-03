# Upstream matrix remaining work: 2026-10-20

## Current snapshot: continuation

This snapshot supersedes older counts below where they conflict. It keeps
independent work queues separate because they overlap.

- Behavior matrix: 52 lanes total, 51 source-backed and one behavior-only.
- Head acquisition: 51/51 source-backed heads are recorded. This does not mean
  all heads have an exact patch-level disposition.
- Exact current-head review count: still unreconciled by repository plus full
  SHA. Do not infer a numerator from the number of receipt files or entries.
- Historical commit window: 1,412 unique repository/SHA rows across 33 streams
  have dispositions. Eight join the partial SHA index; 1,404 remain unjoined,
  not confirmed unreviewed.
- Mastodon rolling week: the latest source query returned 122 commits, while
  the older ledger contains 103 rows and conflicting 7/103 versus 14/103
  completion notes. The 19-row difference is not an exact unmatched-SHA count;
  do not report a current remaining count until the SHA join is done.
- Mastodon 2025: 113/119 were marked open in the last snapshot; stale pending
  exact-boundary refresh and receipt reconciliation.
- Native API/UI: 206 candidates were open in the last snapshot; stale and not
  confirmed defects.
- Qualification: the FE media-hotkey null-guard now has direct regression
  coverage; its focused Vitest run passed 1 file, 28 tests. The BE inbound
  streaming-frame cap and Mastodon `exclude_direct` implementation remain
  unqualified and undeployed because the local Windows BE build cannot compile
  `majic` without `arpa/inet.h`.
- GoToSocial search: local search already supports `is:*`, `has:*`,
  `relation:*`, and `from:*`, searches status content and warning summaries,
  and has PostgreSQL plus optional Meilisearch backends. Its broad SQLite FTS /
  PostgreSQL index redesign is not a safe wholesale port. The separate
  GoToSocial search-overhaul commit remains only partially reviewed; do not
  count it as a closed lane.

There is no defensible single backlog total or percentage. The exact number of
unreviewed patches remains unknown until the SHA-to-receipt joins are complete.

### Next work, in order

1. Join current-head dispositions by repository and full SHA; inspect only the
   genuinely unmatched patches.
2. Qualify the two outstanding BE implementations on a supported Linux test
   runner before considering synchronization or deployment.
3. Resolve the remaining GoToSocial search-overhaul review without repeating
   head acquisition. The microblog.pub retry-limit patch is closed by the
   exact-source receipt below.
4. Reconcile the Mastodon 122-commit weekly query against its 103-row ledger,
   then report the exact unmatched and partial counts.
5. Refresh the stale Mastodon-2025 and Native API/UI queues, closing candidates
   only with exact-source evidence.
6. Join the 1,412 historical rows to full patch-review receipts; missing partial
   index matches are reconciliation work, not assumed review work.

This is the current planning baseline for the matrix audit. The ledgers below
measure different scopes and overlap. They must not be added into one backlog
number or converted into a completion percentage.

## Continuation update: latest review and implementation

- Owncast is closed at v0.3.0 and excluded from the remaining-work queue unless
  new source evidence identifies a new change.
- Current-head acquisition is recorded for all 51 source-backed lanes; the
  behavior-only FediGroups lane is separate. The exact current-head review
  numerator is still unknown because receipts have not been joined by
  repository and full SHA. Do not substitute an older 15/51 checkpoint.
- The historical window contains 1,412 unique repository/SHA rows with
  dispositions. Eight join the partial SHA index and 1,404 do not; the latter
  are receipt-reconciliation work, not automatically 1,404 unreviewed patches.
- The latest Mastodon rolling-week query has 122 commits, while the existing
  ledger has 103 rows and a conflicting 7/103 versus 14/103 review checkpoint.
  The row-count difference is 19, but exact unmatched SHAs remain unknown.
- The stale Mastodon-2025 queue has 113/119 rows marked open, pending a fresh
  SHA join. The Native API/UI ledger has 206 stale candidates, not 206
  confirmed defects. These queues overlap the matrix and must remain separate.
- GoToSocial's search overhaul is partially implemented in canonical BE:
  `content:` and `content_warning:` scope status searches, with scoped queries
  delegated to PostgreSQL when Meilisearch is enabled. Regression tests were
  added, but BE qualification is pending; count this as implemented, not
  verified or deployed.
- Mastodon's hashtag cursor-pushdown patch was reviewed against the local
  query shape. Upstream's cursor uses the same status ID as its tag join, while
  local timeline cursors use Activity IDs and tag membership uses Object IDs.
  Direct predicate pushdown could skip or duplicate results, so no code port
  was selected. The existing `hashtags_objects.object_id` index supports the
  current semi-join.

The useful progress measure is therefore: 51/51 current heads acquired;
exactly reviewed heads still uncounted; 1,412 historical rows with recorded
dispositions but an incomplete receipt join; one GoToSocial search improvement
implemented and awaiting qualification. No single remaining-patch total is
defensible yet.

## Reliable counts

- Behavior matrix: 52 lanes, comprising 51 source-backed lanes and one
  behavior-only FediGroups lane.
- Current-head acquisition: 51/51 source-backed lanes have a recorded head.
  microblog.pub's current SourceHut head is `9c8693ea555d6363c8e56798df640489fa6b4f44`.
  Its retry-limit patch is reviewed and closed in
  `UPSTREAM_MATRIX_SOURCE_REFRESH_2026-10-20_MICROBLOG-PUB-RETRY.md`; the
  remaining GoToSocial search review is still partial. The global exact-head
  receipt join remains unreconciled.
- Current-head implementations: 2 changes are present in canonical FE/BE
  source, both still unqualified and undeployed. The current-head patch-review
  numerator across all lanes is not reconciled.
- Current-head exact patch dispositions: this pass reviewed six more exact
  patches across Lemmy, Castling.club, NeoDB, Hubzilla, and Fedify. The global
  21/50 count remains unchanged until each receipt is joined to the scoped
  repository/SHA inventory. Hubzilla required no source change. Fedify
  `756933d07ed00530bfadf73e176563dcdeb4a7ed` is only partially dispositioned:
  several subfeatures are already covered or inapplicable, but separating
  embedded proof authentication from the declared actor remains an open
  security-design item. The earlier queue-only closure was incomplete.
- Historical window, 2026-09-22 through 2026-09-30: 1,412 unique repository/SHA
  rows across 33 streams have recorded dispositions. Only 8 match the partial
  SHA index; the other 1,404 are unjoined, not confirmed unreviewed.
- Mastodon 2026-10-13 through 2026-10-20: the latest reconciled receipt is
  7 fully reviewed, 1 partially reviewed, and 95 untouched of 103. Six later
  SHA-level review records have not yet been joined to this window, so these
  counts are a last reconciled baseline rather than a refreshed final total.
- Mastodon 2025: 119 commits in the last known queue, 113 listed open. Refresh
  and reconcile this stale queue before treating 113 as current.
- Native API/UI ledger: 1,206 of 1,412 owners closed and 206 open in the last
  known snapshot. These are stale candidate owners, not 206 confirmed defects,
  and they overlap the matrix and commit windows.
- PeerTube seven-day slice: 19/19 substantive commits dispositioned; 13
  translation-only changes tracked separately.

## Prioritized next work

1. Join exact repository/SHA review receipts for the 50 acquired current heads
   and publish a defensible patch-review numerator. Do not infer review depth
   from source acquisition or nonblank ledger dispositions.
2. Continue the exact repository/full-SHA join for current-head receipts. The
   microblog.pub retry hotfix already has an exact patch review; do not reacquire
   or re-review that head.
3. Join the six later Mastodon SHA-level reviews to the 103-commit 2026 window,
   then continue the remaining commit dispositions from that reconciled set.
4. Continue the separate Mastodon 2025 queue, starting from the 113 open
   candidates only after checking its recorded receipt boundary.
5. Triage the 206 stale API/UI owners independently, closing only those with
   direct source evidence and testing any accepted behavior change.
6. Join the 1,412 historical rows to exact review receipts. The 1,404 missing
   index matches are a reconciliation workload, not a claim that 1,404 new
   patch reviews are required.
7. Add direct regression coverage for the FE media-hotkey null guard, qualify
   the BE streaming frame cap and outstanding FEP-8967 change on a suitable
   nonproduction runner before any synchronization or deployment.

## Work completed in this pass

- Correction 2026-10-21: Fedify SHA
  `756933d07ed00530bfadf73e176563dcdeb4a7ed` is merge PR #1299 and changes
  inbox authentication, actorless FeatureRequest handling, JSON-LD context
  snapshots, queue-size fallback, and worker idempotency. The earlier
  queue-only disposition was incomplete. Our BE already has signed actorless
  FeatureRequest handling with signer-origin and collection-owner checks,
  bounded inbox request bodies, and activity/recipient-scoped Oban uniqueness.
  Our JCS proof verifier does not dereference remote JSON-LD contexts, so the
  context-replay issue does not apply to that proof path. The verifier is only
  used for safe forwarding today, not as an independent inbox principal. A
  separate authenticated-evidence design for inbox acceptance remains open;
  do not call this Fedify change fully closed or mark an unqualified auth
  expansion as implemented.
- Fully dispositioned Hubzilla's `mid` URL-encoding patch. No matching `mid`
  query-link behavior exists in the BE web layer.
- No product source was changed in this pass because neither upstream patch
  identified a local defect. No tests, build, lint, synchronization, or
  deployment were run.

## Continuation qualification, 2026-10-20

- Confirmed microblog.pub's canonical source identity and current head SHA
  (`9c8693ea555d6363c8e56798df640489fa6b4f44`). The exact SourceHut patch was
  re-fetched and inspected on 2026-10-21: it changes both retry-limit checks
  from equality to `>=`. The analogous remote-fetch transport path already
  checks `job.attempt >= job.max_attempts`, so this exact retry-boundary item
  is closed with no code port. This does not claim equivalent coverage for
  activity-delivery retry state.
- Ran the focused FE status-keyboard suites through the installed local
  Vitest binary: 2 files and 55 tests passed. These cover the surrounding
  mounted status/keyboard workflows, but do not directly assert the
  missing-attachment media-hotkey guard; that patch remains unqualified.
- The BE 1 MiB inbound streaming-frame cap remains unqualified. No BE source,
  changelog, synchronization, or deployment changes were made in this pass.
- Closed lanes stay excluded from remaining-work counts unless new source
  evidence reopens a specific disposition.

## Continuation update: 2026-10-21

- The WordPress summary/`<!--more-->` behavior and Lemmy private-RSS cache
  candidates referenced by older audit-status notes are already dispositioned
  in exact patch receipts. Do not count them as open or repeat those reviews.
- Lemmy PR #6603 is now confirmed covered end to end in the current canonical
  sources. The BE stores four independent group vote policies, restricts
  settings updates to group managers, reads and emits the ActivityPub Group
  fields, and enforces policies on local and inbound votes while allowing Undo.
  The FE exposes the four controls. Focused source tests exist, but they were
  not rerun in this review pass.
- These implementation steps do not resolve the global current-head receipt
  join. Keep the 52 behavior lanes, 1,412 historical rows, Mastodon weekly and
  2025 queues, and 206 stale API/UI candidates separate; no additive total or
  completion percentage is supported.

## Matrix continuation update: 2026-10-21, after scoped 32/50 checkpoint

- Reviewed Hollo current head `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081` from its exact merge diff. It replaces the Hono server/static-file integration with `srvx`, adds request-draining shutdown, stricter forwarded-header handling, and hidden-file/symlink containment checks. The canonical BE uses Plug/Cowboy, `Plug.Static`, and its existing multipart parser. This is an architecture-specific refactor; the diff alone does not demonstrate a local defect or justify transplanting it. Disposition: reviewed, no direct port selected.
- Reviewed Mitra current head `94f86de087ed287cdca364af8e24fadcd8010dc5` from its exact diff. It changes only `FEDERATION.md`, documenting automatic local FEP-044f quote authorizations and listing future FEP support. The canonical BE already has a dedicated quote-authorization lifecycle, including request/accept/reject/revoke handling and target-deletion revocation. No code change is present in this Mitra commit; broader FEP conformance remains a separate qualification question. Disposition: reviewed, no direct port selected.
- Scoped current-head diff pass: 34/50 reviewed; 16 remain: Castling.club, dokieli, Flohmarkt, Hubzilla addons, Ibis, Iceshrimp JS, Postmarks, Sharkey, WAFRN, XWiki ActivityPub, ZenPub, Streams, Takahē, Vervis, Pleroma, and Iceshrimp.NET. This scoped checkpoint is not the global exact-head receipt join.
- Separate remaining items: three local comparisons (Fedify queued authentication/context handling, Ghost ActivityPub delete-cleanup behavior, and NeoDB discovery-source/dismissal behavior); plus qualification of the BE changes on a supported Linux runner. Do not add these to the 16 as if they were the same queue.
- Global counts remain non-additive: 52 behavior lanes, 51/51 source-backed heads acquired, exact global reviewed-head numerator unreconciled; 1,412 historical rows have dispositions and 1,404 lack a partial-SHA-index join (not presumed unreviewed); the latest Mastodon weekly query has 122 commits against a 103-row ledger, with exact unmatched SHAs unknown; Mastodon-2025 and Native API/UI counts remain stale candidate queues.
- No product source, changelog, test result, synchronization, or deployment was changed or claimed in this update.

## Canonical-count correction and continuation: 2026-10-21

The previous appended `34/50` scoped count was stale and is superseded. The canonical `UPSTREAM_MATRIX_AUDIT_2026-10-21.md` baseline is authoritative: 19/50 current-head diffs reviewed, 31 remaining, plus three local-equivalence/product-fit decisions and one qualification. After the two exact current-head reviews recorded in that audit, the scoped count is 21/50 reviewed and 29 diffs remain. The earlier 34/50 figure must not be used.

## Matrix continuation: exact reviews and work remaining, 2026-10-21

Owncast remains closed and is not part of this pass. Four additional exact
upstream patches were dispositioned without duplicating existing code:

- Lemmy `f4ad406226c27ed16bcd98c9b6408934c9f00f00`, per-community vote
  settings: already covered by the BE/FE implementation and regression tests.
- Lemmy `fc640cf86a130bc897d83dbd06d84c3c7d9b16e3`, Rust/Extism and dependency
  updates plus Clippy changes: toolchain-specific; no protocol behavior to port.
- Castling.club `9425d14be5c78941fbb4d5efecda6ee4dff34eb9`, dependency and
  toolchain updates plus a one-week npm release-age gate: no app-logic port;
  canonical FE already uses Yarn 4.18.1 with `npmMinimalAgeGate: "1w"`.
- NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b`, recommendation source
  filtering and dismissed-item listing: equivalent user-facing source filters
  and bounded per-user dismiss/restore controls already exist in FE. Its
  paginated API is specific to NeoDB's internal recommendation database and
  is not a safe BE API to copy into our federated status cache.

The last reconciled current-head count remains 21/50 reviewed and 29 scoped
diffs open. These new receipts are not added to that denominator until the
repository/full-SHA crosswalk is reconciled. The independent local-comparison
queue drops from three to two: Fedify authentication/context handling and
Ghost ActivityPub delete cleanup remain. Qualification of the pending BE
changes still requires a supported Linux test runner.

Other independently tracked work remains unchanged: 1,412 historical
repository/SHA rows need an exact receipt join (1,404 partial-index misses are
not presumed unreviewed); Mastodon's rolling-week query has 122 commits against
a 103-row ledger with exact unmatched SHAs unknown; the 113/119 Mastodon-2025
and 206 Native API/UI candidate counts are stale and require refresh. These
queues overlap and must not be summed into one total.

## 2026-10-21 backlog snapshot

### Verified counters (overlapping, not additive)

- Compatibility matrix: 52 behavior lanes, 51 with source repositories and one behavior-only FediGroups lane. The previous acquisition snapshot had all 51 source-backed heads acquired.
- Current-head exact-receipt scope: 21/50 reconciled, 29 not yet reconciled. Six exact patches were reviewed in this pass, but the counter is intentionally unchanged until the repo/full-SHA crosswalk is completed.
- Historical review window: 1,412 repo/SHA rows; 8 have partial-SHA joins and 1,404 are still unjoined. Unjoined does not mean unreviewed.
- Recent Mastodon window: 122 commits queried versus 103 ledger rows; exact unmatched SHA count is not yet established.
- Mastodon 2025 ledger: 113/119 entries remain marked open in the last snapshot. Treat this as a stale ledger count pending reconciliation, not a count of known applicable fixes.
- Native API/UI inventory: 206 stale candidates, not 206 confirmed defects.
- Local product-fit comparisons: NeoDB is closed based on the existing source/FE comparison. Fedify remains open specifically for inbox authentication evidence; Ghost remains to be reviewed.
- Backend candidate qualification still needs a supported Linux runner. The prior Windows build failure was a POSIX-header/toolchain limitation, not a product failure, and should not be repeated as a proxy for qualification.

### Prioritized remaining work

1. Reconcile each of the 50 scoped current-head receipts to its exact repository and full SHA, then update the numerator and disposition.
2. Join the 122 recent Mastodon SHAs against the 103 ledger rows and identify exact omissions or duplicates.
3. Continue the historical 1,412-row join, resolving partial and unjoined SHAs before calling them unreviewed.
4. Reconcile the 119-entry Mastodon-2025 ledger and close or substantiate its 113 stale open markers.
5. Triage the 206 API/UI candidates against current BE/FE behavior; promote only demonstrated defects to actionable work.
6. Complete the Fedify inbox-auth evidence design and Ghost review, then qualify any resulting source change on Linux before deployment.

Owncast is not an open audit item in this work plan and was not revisited.
