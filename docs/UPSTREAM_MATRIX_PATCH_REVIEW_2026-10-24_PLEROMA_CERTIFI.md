# Pleroma Current-Head Security Follow-up

Date: 2026-10-24
Canonical upstream: `https://git.pleroma.social/pleroma/pleroma`
Reviewed head: `9edce3a0a65925268beca2d31968250cb8dd5717` (`develop`)

## Finding

Pleroma's current development history updates Certifi to 2.18.0. Its refreshed
Mozilla-derived bundle removes the distrusted emSign C1, C3, and G3 roots. The
Unfathomably BE lockfile still selected Certifi 2.17.0, leaving its default
bundled trust set behind that security update.

The BE already had two relevant defenses: `Pleroma.HTTP.CAStore` filters the
known emSign G3 cross-certificate by its DER fingerprint, and
`Pleroma.HTTP.TLSKeyBlocklist` rejects the eight compromised intermediate
public keys. Those controls are retained; the newer root bundle adds upstream
trust-store maintenance rather than replacing the targeted key checks.

## Applied

- Raised the BE's direct Certifi constraint and aligned vendored Hackney's
  Rebar constraint with Certifi 2.18.0.
- Updated both the application Mix lock and vendored Hackney Rebar lock to
  Certifi 2.18.0 with the package checksums resolved by Mix.
- Recorded the security update in the Unreleased BE changelog.
- Replaced the stale Pleroma GitLab API failure in the provider-head CSV with
  the official Forgejo branch endpoint and its current commit SHA.

## Scope and qualification

This receipt covers the Certifi trust-store change from the reviewed Pleroma
head, not all commits in the 83-commit comparison range. Other Pleroma changes
remain subject to separate patch-level review. No FE source changed. No
production node was updated; the BE batch remains unqualified until it can be
built and its focused CA-store and TLS-key-blocklist tests can run under the
project's supported OTP/Elixir toolchain.
