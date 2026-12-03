# Pending follow-request decisions, 2026-10-02

## Upstream evidence

BookWyrm bc76a31637f71c16bb2afd2f4584dc8aa658661d makes rejection of an
already-removed request harmless. Unfathomably already tolerated repeated
rejection, but its request endpoint also removed accepted followers.

## Adaptation

Request endpoints now use a private pending-only decision flag. The pipeline
claims the pending relationship inside its SQL transaction, after object locks
and before persistence. A lost claim rolls back rather than storing or sending
another Accept/Reject. Explicit follower removal and internal group approval
retain their normal semantics. Approval of a pending legacy request without a
stored Follow returns a 403 client error rather than fabricating a remote
response. Rejection of that legacy pending relationship remains supported.

## Qualification

- The deployed implementation failed six of fourteen request-controller tests.
- The adapted batch passed 335 affected tests, including nine new cases.
- A real two-connection SQL regression proves a waiting claim cannot select
  the pending row after the first connection commits approval.
- Scoped strict Credo comparison: 16 baseline, 15 current findings,
  with no introduced findings. This is not a clean full-project lint claim.
- Changed-file formatting and warning-as-error compilation passed.
- No production users or federation traffic were used as test fixtures.

## Retained review reconciliation

9 NodeBB ledger rows reuse the already-recorded full patch reviews in
UPSTREAM_MATRIX_DELTA_2026-09-30.md and the earlier audit, rather than fetching
those patches again. This is evidence reconciliation, not nine new changes.
The wider matrix audit and final full gates remain open.

<!-- End of UPSTREAM_MATRIX_FOLLOW_REQUESTS_2026-10-02.md. -->
