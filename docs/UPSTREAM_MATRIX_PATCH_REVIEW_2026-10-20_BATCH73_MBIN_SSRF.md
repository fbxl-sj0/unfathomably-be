# Upstream Matrix Patch Review: Mbin SSRF Hardening

Date: 2026-10-20
Scope: Mbin PRs #2225 and #2228, compared with Unfathomably outbound HTTP paths.

## Upstream change

- Mbin #2225 wraps embed fetches with Symfony's `NoPrivateNetworkHttpClient`.
- Mbin #2228 centralizes HTTP client creation through the same private-network
  protection, including redirect destinations.
- The security goal is to prevent user-influenced requests from reaching
  loopback, private, link-local, or DNS-resolved internal addresses.

## Local comparison

- Unfathomably's normal `Pleroma.HTTP` path already applies destination policy
  before connection, pins validated destinations, and applies the policy to
  redirects. Existing wire tests cover private redirect targets and DNS
  rebinding.
- The ActivityPub FediBuzz connector opened its configured event stream with
  direct `Finch.stream/5`, bypassing that common HTTP policy. It now uses
  `Pleroma.HTTP.get/3` with streaming enabled and passes each response chunk
  through the existing event parser, so destination pinning and redirect checks
  are applied without buffering the long-lived response.
- The media-proxy controller checks its signed fetch URL, while the reverse
  proxy client has a `public_only` guard. Whether the media call passes that
  option was not conclusively established in this pass, so media-proxy parity
  remains open rather than being counted as secure by assumption.

## Disposition

FediBuzz's direct-transport exception is repaired in the canonical BE source
and recorded in the BE changelog. Existing guarded-HTTP streaming tests cover
private destinations, redirects, and DNS rebinding at the transport boundary;
the connector-specific integration still needs qualification. Confirm the
media-proxy `public_only` option in a separate follow-up before closing the
broader Mbin SSRF disposition.

## Overall audit baseline

- 51 source-backed project lanes and 52 behavior lanes are in the active matrix.
- Latest-head review baseline remains 4/51 patch-level, 3/51 subject-screened,
  43 not yet reached, and 1 with upstream-head lookup rate-limited. The latter
  three non-patch-reviewed groups together leave 47 lanes without patch-level
  disposition: 3 subject-screened, 43 not reached, and 1 rate-limited.
- Historical snapshot: 1,412 commit rows across 33 repositories. The reviewed
  SHA numerator has not been reconciled, so an exact remaining-commit count is
  not available yet.
- Mastodon snapshot (2026-10-12 through 2026-10-20): 119 subjects screened,
  6 patch-level reviews, 113 still awaiting patch disposition.
- These denominators overlap and must not be added together.

## Manyfold model workflow follow-up

- Manyfold PR #6325 (merged as `3c7da64`) adds a client-side F3D/WASM renderer
  for additional model formats, with click-to-load, a size-based auto-load
  guard, loading progress, and an explicit load-error state. It also adds
  `unsafe-eval` to the script policy to load the WASM package. That CSP
  relaxation is not appropriate for Unfathomably's default hardened policy, so
  the renderer is not transplanted.
- The useful workflow lesson is to make the model file itself actionable even
  when a local interactive renderer is unavailable. Canonical FE now presents
  recognized STEP, STL, 3MF, and related model attachments as post-native links,
  only for HTTP(S) URLs, and keeps them behind the existing media visibility
  control. The focused Vitest process stalled before reporting any cases, so
  this implementation remains unqualified.
- Manyfold PR #7297 (merged as `8415296`) builds its supported-format list from
  registered file handlers and their environments. Do not hard-code a broad
  format promise in Unfathomably; first expose an authoritative BE capability
  source that reflects the actual configured handlers.
- These are two commit-level dispositions, not proof that Manyfold's current
  branch head has been reviewed. The current upstream head SHA was not available
  from the repository-history path used in this pass, so the 51-lane
  latest-head count remains unchanged.
