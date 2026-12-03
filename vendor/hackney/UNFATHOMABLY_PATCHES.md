# Unfathomably Hackney transport patches

Based on the complete source portion of Hex Hackney 4.12.5, with its original
license and notices retained. The Hex archive SHA-256 is
`1727ecbebd79f35fc5f2ad69d4e1b8925cf63f97f9969504c7017e4ba1b43109`.
The two wire-format patches below were reapplied to this release. The
release's Certifi 2.19 requirement supersedes the previous local pin.

Local changes:

- Encode all eight IPv6 SOCKS5 address segments as 16 bits in both numeric and
  local-resolution branches. The original encoding truncated each segment.
- Use one CONNECT authority formatter for the request target and Host header,
  preserving the destination port even at 80 and bracketing numeric IPv6.

The application's public-destination adapter owns address admission, DNS
pinning, original TLS identity, proxy policy and protected pool separation.
Those policies are not implemented by these two dependency patches.

Private wire regressions live in
`test/pleroma/http/hackney_public_destination_test.exs`. This is not a CVE claim
or a claim that every transport has passed equivalent security tests.

When updating Hackney, verify the new package against its published checksum,
compare these two patches with upstream, and rerun the wire contracts before
removing this override. Do not replace it with an unpatched dependency merely
to refresh a version number.

<!-- end of UNFATHOMABLY_PATCHES.md -->
