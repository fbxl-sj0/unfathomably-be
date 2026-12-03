# WriteFreely SSRF patch review: 2026-10-20

This review covers two related WriteFreely commits from the historical matrix
window. It closes the exact transport and IPv6-transition comparisons, not the
entire WriteFreely history or current-head lane.

## Commits reviewed

- `b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89`, `Prevent IPv6 transition-address bypass in federation guards`.
- `5d1bc057e86aafb6888bf301376b46ea5e0620e7`, the corresponding merge commit from a fork.

Both patches add embedded-IPv4 checks for 6to4, Teredo, NAT64, and deprecated
IPv4-compatible IPv6 addresses, validate resolved destinations at dial time,
and limit redirect chains to five hops.

## Local comparison

- `Pleroma.HTTP.PublicAddress` rejects IPv4-mapped/translated, NAT64,
  operator-local translation, deprecated IPv4-compatible, 6to4, Teredo,
  documentation, private, and other special-use ranges. The policy rejects
  transition/tunnel ranges directly rather than trusting their embedded
  address as a routable Internet destination.
- Public-only requests across federation, media, and rich-media pools cannot
  disable address admission through inherited request options. The public
  request path resolves and pins the numeric destination for Gun, Finch, and
  Hackney. Protected proxied HTTP does not let a proxy resolve the origin a
  second time.
- Each redirect is revalidated. Protected Hackney native redirects are
  disabled, and the local federation redirect middleware has a five-hop cap.
- Existing regression coverage includes DNS rebinding, NAT64, 6to4, Teredo,
  IPv4-compatible, mapped, translated, and special-range cases.

Disposition: the security properties are already implemented and locally
stricter in transition-range handling. No runtime code change is warranted.
Focused tests were not run in this review.
