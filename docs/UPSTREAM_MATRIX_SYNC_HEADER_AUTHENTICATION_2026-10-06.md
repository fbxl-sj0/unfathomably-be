<!--
Project: Unfathomably upstream matrix audit
File: UPSTREAM_MATRIX_SYNC_HEADER_AUTHENTICATION_2026-10-06.md
Purpose: Record the native signed-header repairs, executable proof and open comparisons.
Responsibilities: Keep scoped qualification separate from wire-feature and release claims.
Does not claim FEP-070c implementation, actor key discovery or live deployment.
-->

# Native synchronization-header authentication

## Findings and repairs

- RFC 9421 coverage was inferred from any Signature-Input dictionary member.
  The native synchronization gate now uses the same selected signature parser
  as the verifier, after requiring authenticated actor identity. Another valid
  or unverified signature cannot lend its covered fields to the selected one.
- The legacy library returns decoded header names as a list. The native gate
  incorrectly required a binary and silently skipped valid synchronization.
  Both decoded lists and older binary representations are handled.
- Public header parsing now enforces the existing 2,048-byte admission limit,
  valid UTF-8 and complete input boundaries. Separator whitespace is horizontal
  only. URI errors and credentialed origins fail closed instead of raising.

This follows the multiple-signature confusion risk described in
[RFC 9421 section 7.2.6](https://www.rfc-editor.org/rfc/rfc9421.html#section-7.2.6).
Parsed component names are not authentication. The trusted signature and actor
assigns remain required; this patch does not replace their verifier.

## Executable qualification

- 29 new regressions plus seven existing signature/FEP cases: 36 passed.
- Real RSA, Ed25519 and legacy signatures verified with matching fixture keys.
- Selected-label confusion, format confusion, actor mismatch, disabled state,
  duplicate fields, cross-origin URLs and malformed inputs covered.
- Strict Credo: 70 checks over three files, no issues.
- Scoped formatting and warnings-as-errors compilation passed.
- Original synchronization owner with unchanged new API and tests: 18 of 29
  passed, 11 behavioral failures, no remaining fixture failures.
- Exact qualified three-file identity restored after the counterfactual.
- Private PostgreSQL stopped; qualification had no production networking.

This is not proof of actor key discovery, the entire HTTP plug pipeline,
FEP-070c wire delivery, complete federation-matrix compatibility or HA deployment.

## Peer comparisons still open

The complete Pixelfed ca1ac0f2 patch was read together with its exact
[BlockSyncService source](https://raw.githubusercontent.com/pixelfed/pixelfed/ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f/app/Services/BlockSyncService.php).
That snapshot wires up an inbound method its service class does not declare.
Its disclosure path also warrants a native privacy-policy review before copying
block-list sharing. The useful authenticated-header lesson is implemented here;
block-sync capability and its privacy assessment are not claimed complete.

Discourse c02ca7b2 revokes a public published artifact when a topic becomes
private. Fedify 2518e3bb keeps queued personal inbox processing off a shared
signing identity. Their complete patches were read, but the native artifact
revocation and personal signer-context comparisons remain open.

Follower-sync worker uniqueness, snooze lifetime, mutation result handling and
the complete HTTP-plug selected-signer contract remain explicit follow-ups.

## Resource and delivery boundaries

The existing QA source, dependencies and build tree were reused. Two original
source-only preimages total 26,941 bytes. No additional build trees, full
backups, production posts, follows, reactions or DMs were created.

Canonical BE/FE changelogs are updated. There is no FE runtime or asset change.
The live release is not updated by this scoped qualification. Consolidated
tests, dependency/vendor security review, the complete matrix, pending migration
and cache gates, rolling B-to-A deployment and ten-minute page soaks remain open.

<!-- end of UPSTREAM_MATRIX_SYNC_HEADER_AUTHENTICATION_2026-10-06.md -->
