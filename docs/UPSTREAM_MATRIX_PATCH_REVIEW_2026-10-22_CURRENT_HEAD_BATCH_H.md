# Upstream matrix patch review: current heads, batch H

Date: 2026-10-22

## Current-head patches reviewed

- GoToSocial `311cecaeb6e302509c847d20e21185a7ec41d28d` adds punycode-aware
  same-host validation across resolved account/status URIs, advertised URLs,
  and status `attributedTo` values. Unfathomably has existing ActivityPub host
  validators, but this review did not establish that they compare this full
  URI set. This is a security-coverage follow-up; do not blindly reject
  legitimate alias or proxy URLs before examining current validator behavior
  and regression coverage.
- Friendica `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604` fetches an uncached
  PeerTube remote item before continuing the follow workflow when neither a
  Contact nor APContact is already known. Unfathomably has remote actor and
  target resolution paths, but a matching uncached PeerTube follow workflow
  was not proven in this batch. No behavior change made.
- NodeBB `de3e7731ba8eb49d4d055f9e3b61553baec4f85f` updates its JavaScript
  `body-parser` dependency to 2.4.0 for a security fix. This dependency is not
  used by the Elixir BE or the FE package manifests searched in this batch.
- Misskey `fbd637afce6321294c3fcc289adad622c0722780` updates
  `sanitize-html` to 2.18.1 for security. The FE has no `sanitize-html`
  dependency, and the BE sanitizes with `Pleroma.HTML`; no package-level port
  was applicable.
- Pixelfed `99462454d0ccecbf2e27dc8a07e56981b329daa6` converts environment
  permission strings from octal notation for its PHP filesystem driver. This
  is not the BE's configured storage-permission path.
- PeerTube `1e499b13d1ef16d1be2b2707b3e09f750764c43f` remains a translation
  update.
- Owncast `68fac96cf70cbb45d472de1e242e3fb063c657da` updates a Go module
  dependency only.

## Status and next review

- This batch made no source or dependency changes. The GoToSocial URI-host
  invariant and Friendica's uncached PeerTube follow path remain targeted
  comparisons for a later implementation decision.
- Forgejo and Mobilizon current-head API lookups did not return commit data in
  this batch. Their current heads remain unreviewed here; no completion claim
  is made for those lanes.
