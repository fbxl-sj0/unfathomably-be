# Upstream matrix audit batch - 2026-10-20

This receipt separates finite audit corpora. Counts from different windows are
not additive, and overlapping receipts have not been treated as distinct work.

## Remaining work, by corpus

| Corpus | Total | Dispositioned | Still open | Meaning |
| --- | ---: | ---: | ---: | --- |
| Federation execution lanes | 52 | Current unique lane numerator unreconciled | Unknown | 51 source-backed lanes plus behavior-only FediGroups. The last reconciled source-lane snapshot was 4/51 complete, 47 incomplete; later receipts must be SHA-joined before replacing that snapshot. |
| Mapped repository heads | 52 | 36 refreshed | 16 not refreshed | Head refresh is metadata, not patch review. The 36 comprises 32 GitHub sources and four distinct non-GitHub sources refreshed on this pass. |
| Mastodon, 2026-10-13 through 2026-10-20 | 103 | 7 full, 1 partial | 95 untouched; 96 not fully closed | This pass closes commit `5204e8ab940f870dbf13863ee92c48febfc4eedb`. The 68-file moderation synchronization commit remains partial. |
| Mastodon 2025 screen | 119 screened subjects | 6 patch-reviewed | 113 | The full historical corpus denominator and cursor are not reconciled. |
| Cross-project 2026-09-22 through 2026-09-30 | 1,412 rows / 33 streams | Row dispositions uncounted | Unknown | Do not infer progress from the row count or overlap it with the Mastodon windows. |
| PeerTube seven-day substantive slice | 19 | 19 | 0 | 13 translation-only rows were screened separately and are not substantive patch dispositions. |

## Dispositions in this batch

### Mastodon nullable attachment metadata

Commit `5204e8ab940f870dbf13863ee92c48febfc4eedb` makes attachment `meta`
optional and guards the image, video, audio, and quote render paths. The FE
already normalizes malformed or missing typed metadata with `.catch({})` in
`src/schemas/attachment.ts`; its media render path also guards nullable fields.
`src/schemas/attachment.test.ts` already includes a null-metadata audio case.
This behavior is covered in source, so no redundant code or changelog edit was
made. The test suite was not run in this audit batch.

### Mastodon moderation-list synchronization

Commit `23068bd741dbd960590ea51609ae946c75f2b81a` changes 68 files and adds
subscription storage, scheduled fetches, suggestions, automatic application,
retractions, administrator workflows, and audit logging. This pass inspected
the core sync, processing, suggestion-application, scheduler, and service-test
paths only; the commit remains partial and is not counted as fully reviewed.

Safety ideas worth preserving if Unfathomably later adds remote moderation-list
subscriptions are last-known-good data on fetch failure, reviewable suggestions
by default, explicit source ownership, and deliberate retraction policy. The
current local MRF/domain-block surfaces do not have the subscription ownership
model needed to port this feature as a small patch.

The pinned implementation also has issues that make a blind port unsafe:

- `apply_moderation_suggestion_service.rb` references `domain_block` in the
  limited-federation retraction branch before assigning it, and ends the method
  with the misspelled `mmoderation_suggestion` identifier.
- The JSON sync path assumes each array entry is a map with a usable `domain`;
  malformed entries can raise outside its parser/HTTP rescue clauses.
- A successful empty CSV body or JSON array is treated as an empty authoritative
  list and removes prior advisories. That may be intentional for an explicit
  empty list, but needs a clear protocol contract and dedicated tests before
  adopting the synchronization behavior.

No local runtime code was changed from this commit. The local project has no
equivalent remote-list subscription model, and the complete 68-file UI/schema/
migration review remains open.

#### Follow-up review: authorization and lifecycle

This follow-up inspected the new admin policies and controllers, the
subscription/advisory/suggestion models, and the staged foreign-key migrations.
The commit remains partial because the full view, locale, and service-test
surface has not been dispositioned.

- Both new policies require `manage_federation`; the new subscription and
  suggestion admin actions authorize before mutation.
- Subscription creation and updates still carry a TODO for confirming
  dangerous subscriptions. The model validates URL syntax, but this review did
  not establish a complete destination-safety contract for outbound fetches.
- The migrations add domain-block/domain-allow foreign keys without validating
  them in the first step, then validate in a separate migration. This is a
  useful low-lock migration pattern, not a feature to transplant by itself.
- The suggestion dismissal controller has a `TODO: log?` and bulk-updates
  suggestions for the target. That is an auditability gap to consider before
  adopting comparable remote moderation automation.
- The `:applied` response branch redirects to the member route helper without
  an explicit suggestion ID. This appears to be a route-generation defect at
  this pinned revision; it was not runtime-tested here.

These findings do not create a local code change: Unfathomably has no remote
moderation-list subscription or suggestion workflow to which this patch maps.

## Next measurable actions

1. Finish or explicitly defer the 68-file moderation-sync review after checking
   its persistence constraints, authorization, migrations, and remaining tests.
2. Patch-review the 95 untouched commits in the seven-day Mastodon window.
3. Reconcile the 1,412 rows against stable repository/full-SHA dispositions.
4. Continue the 2025 Mastodon queue from the 113 patch-level items still open;
   first establish the full historical corpus boundary.
5. Refresh the 16 mapped repository heads not covered by the current 36-head
   metadata snapshot, then keep refresh coverage separate from patch review.

In the original matrix-review batch, no tests, builds, source synchronization,
or deployments were performed.

## Mastodon status-search visibility comparison

- Mastodon commit `ee95264639c27a2476edbcb05ee3acee3ffab26f` changes the search
  result condition from an empty status list to a non-empty status list before
  rendering the Posts section.
- The FE's shared `src/features/compose/components/search-results.tsx` already
  renders status cards only when `results.statuses.size > 0`; the production
  behavior is correct, so no runtime code change was needed.
- Added `src/features/compose/components/search-results.test.tsx` to lock in
  visibility of a non-empty result set and recorded it in the FE changelog.
  The focused Vitest process started but returned no assertion output; it was
  interrupted after roughly 40 seconds. Treat this test as unqualified.
- This is a patch-level comparison, but no aggregate Mastodon or matrix count
  is changed until the full-SHA receipt index is reconciled.
