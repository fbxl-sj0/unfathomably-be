# Current Matrix Patch Review: Bonfire, Forgejo, ActivityPods, Friendica

Reviewed 2026-10-24. This is a current-head patch review, separate from the
historical 1,412-row ledger and its CSV dispositions.

## Historical CSV handoff

PieFed `gallery posts` row 635 is already marked
`ordered_gallery_attachment_alt_text_workflow_covered_closed` in
`UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`. Its evidence points to the existing
2026-10-23 follow-up receipt. No CSV edit is needed, and the newer 2026-10-24
receipt was not modified.

## Reviewed commits

- Bonfire `bonfire-networks/bonfire-app`, `e88f3cbe9a8fe93dfa4f990dc241fe65eb7c250c` and `abb582d82d045308e9a21f7e5a4d5c424d555cad`: FEP-8b32 integrity-proof work and controls for received edit history and nested-object ingestion.
- Friendica `friendica/friendica`, `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604`: a user-entered remote item URL can resolve to a stored public item when direct contact lookup fails. This is a post-link workflow, not actor follow behavior; existing Unfathomably item/source resolution overlaps, so no duplicate port was made.
- ActivityPods `assemblee-virtuelle/activitypods`, `447325b127c7325b0be1d0a9dbc2783ca0c436e9`: compress profile photos before upload. Its JPEG conversion paints a white background, which can erase transparent avatar edges; no FE port was made without evidence that flattening is acceptable.
- Forgejo `forgejo/forgejo`, `d617e12c7f12483e952f02799d7a5b5bb561e505`: security-marked `happy-dom` update to 21.0.4. The local FE has no direct `happy-dom` dependency; the lockfile occurrence is optional Vitest peer metadata, so this update has no local dependency owner.

## Bonfire integrity-proof disposition

The local BE already has bounded inbound verification for FEP-8b32
`eddsa-jcs-2022` and `mldsa44-jcs-2024` proofs, including exact actor-owned
assertion-key checks. The verifier deliberately rejects `domain`, `challenge`,
and `previousProof`; Bonfire's relay-domain policy cannot safely be accepted
without binding verification to the actual inbox recipient and any relaying
group context. A local outbound signer is not present. Adding one requires a
stable Ed25519 key lifecycle, actor `assertionMethod` publication, correct
object/activity signing order, and cross-implementation vectors. Do not loosen
the current verifier or claim full FEP-8b32 support until that work is
qualified.

## Outcome

No source change was justified by these patches. This continuation directly
reviewed four distinct patch subjects (Bonfire's two related commits count as
one feature area); cumulative reviewed-SHA coverage across the 54-ref current
head snapshot remains unreconciled, so no total or percentage is claimed. No
tests, builds, FE synchronization, changelog changes, or deployment were
performed in this review-only batch.

Next: continue the current-head patch review from the canonical provider
snapshot, then join exact reviewed SHAs to that snapshot separately from the
historical CSV ledger.
