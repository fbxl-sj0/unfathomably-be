<!--
Project: Unfathomably peer audit
File: UPSTREAM_MATRIX_COUNTER_MAINTENANCE_2026-10-01.md
Purpose: Record Mitra maintenance lessons, local adaptations and qualification.
Responsibilities: Explain invariants, evidence and the remaining remote-pruning review.
This document does not claim completion of the complete upstream matrix audit.
-->

# Account maintenance and Mitra audit checkpoint

The review window is inclusive `2026-09-22T13:59:07Z` through exclusive
`2026-10-01T00:00:00Z`, selected by committer date. All five Mitra patches in
this window were inspected. Their dispositions are recorded in
`UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`.

## Peer lessons and local boundaries

| Mitra commit | Lesson and disposition |
| --- | --- |
| `1f94a61e7b2654caa70933753ee942dc80134941` | Post-deletion accounting must survive concurrency. Adapted locally using an account row lock and authoritative Delete targets, not Mitra's table-wide post lock. |
| `36617bff64cf1eda63a4e2fcc5d875e68e65eb8b` | An apparently empty actor may own group content. Local registration cleanup now protects native actors, quiet libraries and owned resources. The complete remote-profile pruning candidate assessment remains open. |
| `bd28491585fb0012662086f6c18213042497bfe3` | Observe PostgreSQL blocking to make concurrency tests deterministic. Applied to the recount regression; the peer changelog is not another runtime feature. |
| `839afa8ae76a925a94f0feed206c48eeb50186b9` | Exercise both removable and retained profiles. Added local retention regressions, without claiming the remote-pruning path fully assessed. |
| `5e90c65a6afa0a82250b077e50788a8eea9309c4` | Reference-only changelog adjustment. Reviewed; no independent runtime change to port. |

Unfathomably boosts do not increment the public status counter. Mitra's repost
accounting must not be copied into a different counter contract.

## Implemented invariants

1. A recount locks and reloads the account before reading its public objects.
   Atomic Create/Delete counter updates take the same account row lock, so a
   recount cannot overwrite a concurrent increment. Explicit zero remains valid;
   missing accounts return `{:error, :not_found}`.
2. Recounts include the seven supported status types: Note, Question, Audio,
   Video, Event, Article and Page. Public addressing may be in `to` or `cc`, as
   an array or a legacy scalar. Private notes, catalogue/resource records,
   Tombstones and boosts are not counted as public statuses.
3. Delete side effects reload the canonical object from PostgreSQL after the
   existing pipeline mutation lock. A stale HA cache cannot turn a committed
   Tombstone into another status-count decrement. Existing authorization,
   signature validation and target-alias normalization are preserved.
4. A successful no-op counter repair forces a timestamp-only update. This lets
   the oldest-account batch rotate without publishing a profile Update or post.
5. Abandoned-registration candidates and their locked recheck share one query
   policy. Non-Person actors, owned objects and quiet library entries are
   retained even when there is no timeline activity. Native authority fields
   are checked in their stored scalar/array forms; no remote fetch is required.

Postgrex encodes JSONB parameters itself. These queries pass the native public
or actor URI; pre-encoding it would compare against a URI containing JSON quotes.

The wider qualification also exposed an existing block-policy defect:
`CommonAPI.reject_follow_request/2` intentionally supports accepted followers,
but unconditional block cleanup bypassed `:activitypub, :unfollow_blocked`.
Reverse accepted follows now obey that option. Pending requests are still
rejected in both directions, and outgoing accepted Follow envelopes are still
retired even after their relationship rows disappear. The explicit rejection
API retains its existing behavior.

## Qualification and retained evidence

- The isolated database was checked as `pleroma_discovery_test` before testing.
- With the corrected deterministic harness, the original runtime passed 3 of
  13 focused tests and failed all 10 newly added maintenance regressions.
- The repaired runtime passed all 13 focused tests.
- The reverse-unfollow failure reproduced independently on both the original
  runtime and the counter-only patch. Broader tests caught an over-narrow
  outgoing-Follow guard; that guard was corrected before release.
- Final qualification passed all 454 affected tests, including account,
  object, side-effect, pipeline, CommonAPI and maintenance tests. Twelve new
  regressions are included across the changed test files.
- Formatting and warnings-as-errors compilation passed. Every configured
  strict Credo check was applied to the seven changed Elixir files, with a
  multiset comparison against the five original files. No new or worsened
  findings are allowed. The exact retained baseline counts are in the checkpoint
  evidence; this is not a claim that inherited full-project lint debt is gone.
- Initial JSONB and sandbox-ownership qualification failures were retained,
  not hidden by disabling assertions or checks.

Local evidence is retained under
`~/.codex/state/unfathomably-matrix-counter-maintenance-20261001`.
Rolling deployment verifies immutable release hashes, core-source parity,
unchanged frontend assets and operator configuration, two connected BE nodes,
replicated media and unchanged PostgreSQL roles. Deployment state and final
post-rollout signals are recorded separately in the retained checkpoint.

No production test posts, follows, reactions, DMs or registrations were created.
No database migration or frontend source change is required for this batch.
The full matrix audit, complete dependency/vendored review and final all-page
ten-minute browser/backend soak remain separate, unfinished obligations.

<!-- end of UPSTREAM_MATRIX_COUNTER_MAINTENANCE_2026-10-01.md -->
