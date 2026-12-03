# Lemmy patch review: inbound health and image proxy

Scope: selected Lemmy commits from the 2026-10-01 through 2026-10-21 window.
This is not completion of the Lemmy lane or the full matrix audit.

## Reviewed patches

- PR #6679, `Mark instance as alive if activity is received from it`, calls
  the instance liveness update from the shared inbox hook after HTTP signature
  verification. Lemmy caches the dead-instance ID set, updates `updated_at`
  only for a peer currently classified as dead, then invalidates that cache so
  federation scheduling can resume. This is a strong self-repair pattern.
- Unfathomably's existing release notes describe a reachable-host marker that
  can cancel an outstanding reachability probe. The exact authenticated inbox
  insertion point and marker call are not qualified in this review; do not add
  a second liveness model or mark hosts from unverified request data. Follow-up
  must prove that accepted signed inbox activity from a previously unreachable
  actor host clears the local probe state, while invalid or unsigned activity
  cannot.
- PR #6691, `Security hardening for image downloading`, percent-encodes image
  names before interpolating them into Pictrs paths and rejects proxy URLs
  outside HTTP and HTTPS. This prevents path/query manipulation and unsafe URL
  schemes in Lemmy's image service path. The Pleroma media-proxy call site has
  not been matched here, so this is not yet a local defect or a backport.
- PR #6603, group vote settings, was reviewed separately in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_LEMMY_VOTE_SETTINGS.md`; its local
  implementation is substantially present, with existing-vote reconciliation
  remaining a separate behavioral gap.

## Qualification

- No source change or deployment was made for these patches.
- The local focused WebFinger regression test did not reach ExUnit on Windows:
  dependency `:gun` compilation failed because the build environment has no
  `uname`. This does not qualify or disqualify either Lemmy candidate.

## References

- https://github.com/LemmyNet/lemmy/pull/6679
- https://github.com/LemmyNet/lemmy/pull/6691
- https://github.com/LemmyNet/lemmy/pull/6603

