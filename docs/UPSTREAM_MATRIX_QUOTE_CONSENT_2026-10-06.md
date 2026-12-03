# Native quote-consent comparison: checkpoint 106

## Primary comparisons

- Pixelfed `97d212685a435562314fc50b4a9faec36026f307`: preserve revoked grants,
  bind consent to its quoting object, deliver revocations to non-followers,
  and compare origins without treating host spelling as object identity.
- WordPress ActivityPub `9b0615f181046497885bc374e59d8f9e0eab600d`: independent
  requests for different quoting posts, exact author/target/instrument binding,
  superseded answers, remote stamp verification, and stamp deletion.

Both retained primary patches were reviewed completely from the immutable
audit snapshots. Existing native code already binds fetched stamps to the
quoted author, both objects, and issuer origin. Host casing is already handled
in origin comparison; actor/object IDs must not be globally lowercased.

## Source repairs

- A revoked ledger row is now terminal, including when a stale caller uses the
  ordinary transition entrypoint without an explicit allowed-state list.
  A new request for that same quote receives Reject without erasing revocation.
  Another quoting object remains independent, even with the same author/host.
- Accept verification must be durably queued before its helper reports success.
  Accept/Reject side effects propagate quote-helper errors to the enclosing
  pipeline instead of returning success unconditionally. Failed quote-response
  effects roll back their activity insert so the same wire activity can retry
  its missing handoff after recovery. Other activity failures are not silently
  reinterpreted by this targeted rollback. Existing job uniqueness
  conflicts remain valid handoffs; unrelated response branches retain their
  existing behavior.
- A stamp revocation must identify the current grant as well as its author and
  the two posts. The grant URI is rechecked under the ledger row lock, so a late
  Delete of an old stamp cannot withdraw a replacement grant. Duplicate valid
  revocations are harmless. Malformed documents return ordinary error tuples.

The Pixelfed host-only grant-sharing implementation was not copied: native
stamp verification continues to require the exact quoted author and objects.
Existing target-delete and stranded-verification workers are bounded and retain
their durable delivery/recovery paths. No claim is made that every such worker
or every third-party consent workflow has passed the live matrix here.

## Qualification scope

The new lifecycle suite exercises ordinary and stale transitions, repeated
requests, independent quoting objects, stamp binding, queue failure, job
uniqueness, response side effects, and the real activity pipeline. It uses only
the reused network-isolated social-b QA database, never production content.
Original-source proof and strict focused results are recorded separately in
`native-106-qualification.json` after the processes finish.

Real signed inbox/router checks, pre-publication third-party handshakes,
private-object visibility, full federation matrix, FE workflows, consolidated
release checks, HA deployment and browser soaks remain required. These retained
comparisons must not be closed solely because focused tests pass.

## Resource accounting

Three source-only preimages total 115,815 bytes. Existing dependency/build trees
and private PostgreSQL are reused. No source-tree, build-tree, database or media
backup is created. Qualification shuts down the private database afterward.

<!-- end of UPSTREAM_MATRIX_QUOTE_CONSENT_2026-10-06.md -->
