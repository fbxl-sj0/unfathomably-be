# Gancio downstream action contracts

The retained Gancio commit `e91646cea00c3a2e8a6b08b39973eb69bb5ddff8`
adds adversarial activity, HTTP-signature and object-integrity tests. Its
signed-request comparison is recorded separately in checkpoint 083. This
comparison exercises native persisted state rather than treating a signature
test as proof of authorization or idempotence throughout the pipeline.

## Native repair

Like validation runs before the object mutation lock. A competing delivery can
persist its Like after validation but before another worker acquires the lock.
The latter must query the existing actor/object Like again under that lock,
before persistence, notification creation and delivery side effects. Different
actors remain independent. Ordinary sequential duplicate validation is retained.

The regression harness deterministically inserts the competing winner between
validation and lock acquisition. It reproduces the stale validation decision;
it is not represented as a two-connection PostgreSQL concurrency test.

## Native contracts

- Delete and Update reject a different known actor, even on the same host.
- Undo rejects another actor's Like or Follow without changing stored state.
- Repeated Like, Follow and Delete deliveries preserve their intended state.
- Fresh Follow envelopes still receive their own Accept responses.
- Incoming Unfollow uses the native Transmogrifier relationship-cleanup path.
- Unfollowed remote actors can submit ordinary public Notes and Events.
- Repeated Create envelopes cannot overwrite or duplicate the stored Event.

Gancio's follow/trust restrictions are not copied as a blanket local policy.
Unfathomably's ordinary public federation remains available to unfollowed peers.
Its stored aggregate field is `like_count`, not `likes_count`.

## Qualification boundary

The initial twelve-case baseline passed nine cases and reproduced the losing
Like being persisted. Two other failures were harness assumptions about the
count field and incoming Unfollow entry point, corrected without changing
production behavior. Final focused qualification passed all 110 cases: 16 new contracts and
94 existing controls. Strict compilation, formatting and the named three-file
Credo scope passed with the project checks unchanged. The accidentally broad
1,823-file Credo failure is retained as an open consolidated-lint signal. Consolidated tests, builds, actual-wire coverage, HA deployment and
the complete browser/backend soak remain release gates.

<!-- End of UPSTREAM_MATRIX_GANCIO_ACTION_CONTRACTS_2026-10-05.md. -->
