# WriteFreely Federation Address Guard Review - 2026-10-18

## Upstream change

WriteFreely commit [`b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89`](https://github.com/writefreely/writefreely/commit/b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89)
addresses GHSA-22qx-x758-m72p. It applies a shared address check to resolved
federation destinations, validates each connection at dial time (including
redirect destinations), bounds redirects, and extracts embedded IPv4 addresses
from 6to4, Teredo, NAT64, and deprecated IPv4-compatible IPv6 addresses before
applying the IPv4 deny rules.

## Unfathomably disposition

The initial audit note incorrectly described a gap in the canonical backend.
Canonical BE already rejects the entire deprecated `::/96` range, with tests
for `::7f00:1` and `::808:808`; its shared HTTP policy also forces public-only
validation for federation, rich-media, and media pools, including redirects.

The active `pleroma` working-tree copy was weaker: it applied IPv4 policy to
the embedded value and therefore accepted `::808:808`. This pass aligned that
copy with canonical BE by rejecting the full IPv4-compatible range and adding
regression cases for loopback, private, and globally routable embedded IPv4
values. The canonical runtime code did not need a duplicate patch.

Tests and builds were not run in this continuation. The working-tree change is
unqualified and not deployed.

## Follow-up: dial-time SSRF comparison closed (2026-10-20)

The reviewed upstream commit `b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89` installs a `DialContext` guard, limits redirects, and classifies IPv6 transition addresses. The canonical BE has an equivalent protected transport using a different design: `Pleroma.HTTP.PublicRequest` validates the complete DNS answer set, rewrites direct and proxy targets to the selected numeric address, and retains the original authority for Host and TLS identity. Redirect requests pass through the guarded adapter again.

Existing wire fixtures cover public-first/private-second DNS answers that must not reach a socket, late Tesla URL rewrites, relative redirects, transition-address redirect rejection, and the actual redirect budget across the protected adapters. Relevant tests are `finch_public_destination_test.exs`, `hackney_public_destination_test.exs`, and `public_redirect_wire_test.exs`.

Disposition: no duplicate runtime port is justified. The current-head comparison is complete; execution of the BE tests remains unqualified due the available toolchains and is tracked separately from patch disposition.
