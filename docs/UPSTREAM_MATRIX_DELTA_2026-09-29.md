# Upstream matrix delta: 2026-09-29

This note records the next focused 2026 commit review. It is not a claim that
the full federation matrix has been re-audited.

## WordPress ActivityPub

- [Accept sender binding](https://github.com/Automattic/wordpress-activitypub/pull/3377): already enforced by `AcceptRejectValidator` for ordinary Follow targets. Reviewing the permitted Funkwhale Library-owner exception exposed a separate side-effect bug: the relationship was changed for the signer rather than the stored Follow target. Fixed for Accept and Reject with regression coverage.
- [Update and Undo actor binding](https://github.com/Automattic/wordpress-activitypub/pull/3360): already enforced by the corresponding object validators.
- [Signed request-target query strings](https://github.com/Automattic/wordpress-activitypub/pull/3369): the legacy signature verifier already tries the raw query-bearing target before its compatibility fallback.
- [Public-only shared-inbox Deletes](https://github.com/Automattic/wordpress-activitypub/pull/3621): covered by the signed shared-inbox enqueue and normal Delete pipeline; unlike WordPress, this path does not require a local-recipient loop. An exact end-to-end regression test remains useful.

## Mobilizon

- [Announce audience correction](https://framagit.org/kaihuri/mobilizon/-/commit/5b54103651505895e40187e4bec628eba11a559d): the local Announce builder computes its own recipients rather than copying the embedded object's `to` and `cc` values.
- [Group-event editor authority](https://framagit.org/kaihuri/mobilizon/-/commit/6c5a58206d857b9cfa3d71871c7028bba6a1086a): local event editing currently requires the creating actor. Group-member editing is a larger product decision and is not claimed implemented.
- [Upcoming event ordering](https://framagit.org/kaihuri/mobilizon/-/commit/5ca33536960c879ac2d47779dcdce1571cc511de): local Event discovery already orders by start time. This pass also moved duplicate-Create exclusion ahead of pagination so duplicate envelopes cannot hide the next event.

<!-- end of UPSTREAM_MATRIX_DELTA_2026-09-29.md -->
