# September 2026 federation matrix follow-up

Purpose: Preserve patch-level findings from the September matrix review so the
remaining implementation work is not mistaken for a completed audit.

This note records reviewed upstream behavior and local dispositions. It does
not replace the main federation test matrix or prove deployment readiness.

## Review window

- PeerTube `develop`: 52 commits returned for September 1-26. Titles were
  screened; selected queue-resilience and logging patches were read.
- WordPress ActivityPub `trunk`: 96 commits returned for September 1-26.
  Titles were screened; inbox, signature, request-error, and quote patches
  were selected for patch review.
- Funkwhale `develop`: 28 commits returned for September 1-26. Selected
  library-privacy, service-actor, alternate-link, and player patches were read.
- Kaihuri Mobilizon `main`: no commits returned in that window. The latest
  default-branch commit observed during this review was from June 2026.

These counts describe the branches and query window, not complete review of
every changed line in every commit.

## Applied and qualified

- WordPress's inbox-read fixes led to inspection of our authenticated
  `/users/:nickname/inbox` route. Unrecognized query names reached
  `String.to_existing_atom/1` and could raise. The BE controller now ignores
  names that are not existing atoms, with a regression test. The focused
  regression passed in the isolated qualification checkout on September 29;
  the canonical BE source was already present on both live nodes. This is not
  a claim that the full release gate or every inbox variant has passed.

## Open findings

- WordPress ActivityPub added a FEP-044f quote request flow and clears an old
  request when an edited quote changes its target. Our BE has QuoteRequest,
  acceptance, rejection, policy, authorization-document, and revocation
  support. Its authorization record is unique by quoting object, and the
  existing Update reconciliation only verifies a new authorization when
  `quoteUrl` is unchanged. Investigate and implement atomic retargeting that
  invalidates the old grant, adjusts quote counts, evaluates the new target's
  policy, and sends a new request where required. Add local and remote edit
  regression tests. Do not treat the current tests that reject a swapped
  authorization as coverage of the full retarget lifecycle.
- WordPress stopped exposing `bto` and `bcc` on authenticated inbox reads and
  streams. Our BE's shared ActivityPub views already strip blind recipients;
  a signed-delivery-to-authenticated-inbox regression now checks both the
  activity and nested object in the collection response. Qualification is
  still required before treating this as a release-gate result.
- Funkwhale playback follow-up: the actual player patch is `5e11bfda`, not the
  library-privacy patch `63aa54cf` cited in the original source list. The BE and
  FE now preserve bounded advertised sources, track-level listen fallbacks,
  and known-provider MP3 conversion URLs. Qualification and live rollout are
  still required; see `UPSTREAM_MATRIX_AUDIO_2026-10-01.md` and the continuity
  ledger rather than treating a source change as deployment proof.
- The FE now guards `meta.original` before using it in `status-media.tsx`.
  The canonical FE passed `yarn check` on September 28, but that local run
  used Node 24 while the package requires Node 26.3.1 or newer. A supported-
  toolchain release gate is still required before another FE rollout; the
  earlier type error is no longer a current finding.

## Reviewed without a direct port

- PeerTube's Redis connection retry options are specific to BullMQ/ioredis;
  Unfathomably's primary job queue is PostgreSQL-backed Oban. Its collection
  logging patch prompted review of our reply-fetch worker, whose bounded
  collection and object identifiers are already carried in Oban job args.
- Funkwhale's actor-scoped library privacy fix does not map directly to our
  authenticated local audio-library list, whose query filters by the signed-in
  owner's ActivityPub ID. This does not establish that every other library
  exposure is safe.

## September 26 Pixelfed follow-up

- Pixelfed `74b17e9a2640` creates recovery codes only after TOTP verification.
  Unfathomably already returned initial codes on verified confirmation, but
  its legacy GET endpoint still generated codes before MFA was active. The BE
  now returns HTTP 405 for GET in every MFA state; the active-MFA POST path
  still requires password and current factor. Controller regressions cover
  both an unfinished setup and an existing code list. This note records the
  source change, not release qualification.
- Pixelfed `2cc3c9b84bcf` makes NULL reply counts safe for atomic increments.
  `Object.increase_replies_count/1` and `decrease_replies_count/1` already use
  SQL `coalesce` around their JSONB counter, so no local change is needed.

Primary sources:

- https://github.com/Automattic/wordpress-activitypub/commit/9b0615f18104
- https://github.com/Automattic/wordpress-activitypub/commit/9b7d30880b2a
- https://github.com/Chocobozzz/PeerTube/commit/c728605ebd11
- https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/63aa54cf72
- https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/5e11bfda
- https://codeberg.org/fediverse/fep/src/branch/main/fep/044f/fep-044f.md

<!-- end of UPSTREAM_MATRIX_SEPTEMBER_2026_FOLLOWUP.md -->
