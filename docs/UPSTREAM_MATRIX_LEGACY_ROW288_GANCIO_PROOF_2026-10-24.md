# Legacy Matrix Row 288: Gancio inbound Object Integrity Proof

Date: 2026-10-24

Scope: close historical ledger data ordinal 288 only. This is a security and behavior comparison of les/gancio commit 28181f0c8198848262158e405a87d9ff37de2fa7. It does not close unrelated current-head review work.

## Upstream behavior

The official patch changes server/federation/object_integrity_proof.ts and the user-inbox route. The route calls verifyProof(activityData), then checks activityActor, and only afterward returns 401 when the HTTP signature is absent or invalid. Proof verification resolves the proof verificationMethod actor, so an unauthenticated request can trigger remote key/actor lookup before the HTTP-signer gate. The patch also logs the raw proof and logs the signature and canonicalized document bytes at info level.

The route passes a third proofActor argument to handleActivity. At this commit, the inspected server/federation/handlers.ts implementation declares only activity and activityActor parameters and does not consume a proof actor. The extra runtime argument therefore adds no handler authorization or identity semantics in that source snapshot. The route still requires the HTTP signature, so the change is not proof-only admission.

Primary evidence: https://framagit.org/les/gancio/-/commit/28181f0c8198848262158e405a87d9ff37de2fa7

## Local comparison and disposition

Unfathomably already has a bounded DataIntegrityProof verifier with an explicit cryptosuite allowlist, exact actor assertion-key binding, proof lifetime checks, and resource limits. ForwardedActivityVerifier uses it for the narrowly defined forwarded-origin case. Ordinary inbox requests are authenticated by the HTTP-signature path before ActivityPubController queues them; the asynchronous receiver has no generic proof-actor consumer.

Do not copy Gancio's route ordering or raw proof logging. Extending synchronous proof verification to every authenticated inbox request would add remote key-fetch work without a defined handler or authorization consumer, and rejecting a proof that current receivers otherwise ignore can reduce interoperability. Keep proof validation scoped to the existing forwarded-origin semantics until a concrete protocol behavior requires generic inbound proof handling and can be processed without doing remote fetch work ahead of inbox admission.

Disposition: native_bounded_integrity_proof_safe_noport_closed. This closes the exact comparison, not all Data Integrity proof work.

## Ledger accounting

- Historical row 288 was open before this review and is closed here.
- The reconciled prior tally was 1,408 dispositioned / 4 open / 1,412 total, including 202 dispositioned / 4 open in the original 206-candidate cohort.
- After this row: 1,409 dispositioned / 3 open / 1,412 total, including 203 / 3 in the 206-candidate cohort.
- Remaining open cohort owners: Gancio 28181f0c8198848262158e405a87d9ff37de2fa7 is closed; Mobilizon 1bf5107a027066fddb4117c60fd5850c643ae2fb and b00757c22341e829270de39673cc4df52e7b1c20; Pixelfed ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f.
- No product source, product changelog, test, build, or deployment changed.

<!-- End of legacy row-288 receipt -->
