# Upstream Matrix Patch Review: 2026-10-19 Batch 49

## Mastodon Data Integrity Proof updates

Reviewed Mastodon PRs #39530, #39701, #39728, #39754, #39760, and #39522.
The existing Unfathomably verifier already required `proofPurpose`, enforced
the signed-context prefix for `eddsa-jcs-2022`, checked proof expiration after
key resolution, and used RFC 8785 JCS canonicalization. Those EdDSA behaviors
remain unchanged.

Added `mldsa44-jcs-2024` verification as a distinct path. It accepts only an
assertion-delegated `Multikey` controlled by the signing actor, enforces the
ML-DSA-44 public-key and signature lengths, accepts base64url Multibase and
base58btc Multikey public keys, binds the proof configuration to the document's
complete context, and invokes cryptographic verification only when the runtime
advertises ML-DSA-44 support. Unsupported runtimes reject this proof normally;
they do not fall back to another verifier or change HTTP signature behavior.

The W3C Quantum-Resistant Cryptosuites document is still a Working Draft. The
implementation is intentionally limited to the exact `mldsa44-jcs-2024`
cryptosuite now used by Mastodon, and does not add proof issuance or advertise
other post-quantum suites.

## Owncast source reconciliation

Owncast is closed out as canonical source `owncast/owncast` v0.3.0. The older
“0.25” reference was a mistaken v0.2.5 notation, not a competing checkout.
Batch 48 records the reconciliation; no Owncast lane is being silently skipped.

## Qualification and continuity

- Added a runtime-generated ML-DSA-44 proof regression test, with an explicit
  fail-closed assertion on runtimes that do not expose ML-DSA-44.
- Tests were not run in this Windows checkout: previous qualification attempts
  exposed recursive Make behavior for the space-containing path and a
  POSIX-only `majic` build dependency. No Linux runner receipt is available in
  this batch.
- No FE files or live social nodes were changed. Do not deploy this batch until
  the focused backend test passes on a supported Linux OTP/OpenSSL runtime.
- The latest reconciled refreshed-head inventory remains 24/52 lanes. The
  53-row source census is separate, and hosted FediGroups behavior-source
  mapping remains unresolved.
