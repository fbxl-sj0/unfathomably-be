<!--
Project: Unfathomably upstream matrix audit
File: UPSTREAM_MATRIX_PROOFS_2026-10-01.md
Purpose: Record selected Fedify proof lessons, local repairs and evidence.
Responsibilities: Distinguish reviewed patches from broader candidate coverage.
This file does not claim complete matrix review or portable-actor support.
-->

# Fedify proof review and local validity repairs

## Scope

The frozen matrix window follows 2026-09-22T13:59:07Z and ends before
2026-10-01T00:00:00Z. The captured Fedify history contains 289 commits.
Filtering subjects identified 129 identity/proof candidates, including merges;
that is a screening result, not 129 completed patch reviews. This batch reviewed
four specific official patches. The complete 53-source matrix audit remains
in progress, and no overall reviewed-through cursor was advanced by this batch.

## Patch dispositions

- [87ce3465](https://github.com/fedify-dev/fedify/commit/87ce346545628c22b235781a4774f7a03e784377): detach only the outer legacy signature before compound-proof work. Nested signed data must remain intact. Unfathomably's identity statement verification already retains additional signed properties; new cryptographic regression coverage proves that removing one invalidates its signature.
- [ae1f525f](https://github.com/fedify-dev/fedify/commit/ae1f525f2c85a01eb4f85deb9695f4484a42e35d): avoid processing raw contexts and key data merely for internal observations. Our verifier uses bounded JCS and did:key decoding without remote JSON-LD processing; no equivalent telemetry fetch was found to port.
- [302d780b](https://github.com/fedify-dev/fedify/commit/302d780bf0d56dbe3e61ff712a04d00bd90aa535): reject unusable legacy-signature markers before expensive work. Our forwarded verifier already bounds and checks the supported marker before canonical-origin refetch. Its origin-binding model is not a claim of general legacy JSON-LD cryptographic verification.
- [775bbc35](https://github.com/fedify-dev/fedify/commit/775bbc35035722d1233552f716584087901641fc): preserve the child's own context when forwarding a signed portable object. Full FEP-ef61 portable IDs, gateway controllers and routing are a separate capability, not implemented by accepting identity-proof metadata.

## Confirmed local repairs

Identity proofs previously parsed creation timestamps without checking whether
creation was in the future or a declared expiration had passed. Verification
now rejects future creation beyond a five-minute clock-skew allowance, malformed
expiration timestamps, expiration not after creation, and expired proofs. The
clock-skew allowance never extends expiry. The limit is local policy, not a
claim that the W3C cryptographic algorithm mandates this exact allowance.

Previously verified cached statements are filtered at account rendering, actor
attachment rendering, and the account identity-proofs API. Their original signed
maps remain unchanged in storage. The presentation helper is deliberately not a
replacement for verifying untrusted input, and these proofs do not authorize
account migration or merging.

Repeated valid statements for one subject previously filled the eight-proof
budget before the final deduplication, hiding later distinct identities.
Deduplication now happens as statements are accepted. The 64-attachment scan
budget, eight-distinct-proof cap, signature checks and actor/subject binding
remain enforced.

Primary references:
[W3C Data Integrity validity guidance](https://www.w3.org/TR/vc-data-integrity/#relationship-to-verifiable-credentials),
[the draft FEP-c390](https://codeberg.org/fediverse/fep/src/branch/main/fep/c390/fep-c390.md),
and [its independent signed test vector](https://codeberg.org/fediverse/fep/src/branch/main/fep/c390/fep-c390.feature).
FEP-c390 is draft; this batch does not describe it as approved.

## Qualification

- The original verifier passed six of 14 new/existing unit cases and failed eight: five direct validity/capacity regressions and three calls to the new presentation helper, which did not previously exist.
- Original actor rendering independently reproduced both existing view-test failures: 24 of 26 passed. The serializer intentionally omits empty extension maps. Corrected assertions retain coverage that remote actors do not advertise local endpoints and unknown chat support is not declared.
- The new account-rendering fixture was corrected to pass its viewer, and its endpoint fixture now persists proof evidence from the reloaded database record. No production visibility check was weakened.
- All 190 identity-proof, presentation, account-view, actor-view and account-controller tests passed with warnings treated as errors.
- Changed-file formatting and warnings-as-errors compilation passed.
- Strict affected-file Credo comparison: 12 baseline findings, 12 current findings, zero new findings. Whole-repository lint is not claimed clean, and no check was disabled.
- The canonical patch contains four runtime files, three test files, CHANGELOG.md and this audit record. FE, schema, locks, version, runtime configuration and media are unchanged.

## Deployment

The qualified nine-file artifact is ready for a B-then-A rolling deployment.
Deployment identity and production verification are recorded separately in the
continuity ledger; qualification alone is not a live-deployment claim.

<!-- end of UPSTREAM_MATRIX_PROOFS_2026-10-01.md -->
