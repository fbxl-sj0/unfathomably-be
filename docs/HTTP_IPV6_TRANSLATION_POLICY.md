# HTTP IPv6 translation policy

The public HTTP destination guard accepts RFC 6052's well-known
`64:ff9b::/96` prefix only when its final 32 bits represent an IPv4 address
accepted by the existing public IPv4 policy. The original IPv6 tuple remains
the dial destination; the guard does not resolve it again or downgrade to IPv4.

The operator-local `64:ff9b:1::/48` prefix remains denied. RFC 8215 permits
local mapping arrangements, so its last 32 bits cannot safely be assumed to
identify its eventual destination. Deprecated IPv4-compatible, 6to4 and Teredo
addresses also remain denied rather than enabling an untested tunnel policy.

IANA's non-global dummy, benchmarking and SRv6 allocations are denied.
The `2001::/23` protocol-assignment block is denied except its specific
public service allocations: `2001:1::1`, `::2`, `::3`, `2001:3::/32`
and `2001:4:112::/48`. Identifier-only ORCHID/DRIP allocations are not
treated as ordinary public HTTP routes. Explicit operator allowlists retain
their existing meaning and must be administered as a separate trust boundary.

FE embedded-frame literal-address checks mirror these classifications. They
are defense in depth, not a DNS rebinding or server-side network firewall.
Unit address-policy tests do not by themselves prove NAT64 translator, proxy,
TLS or foreign-server interoperability.

References:
- https://www.rfc-editor.org/rfc/rfc6052.html
- https://www.rfc-editor.org/rfc/rfc8215.html
- https://www.iana.org/assignments/iana-ipv6-special-registry/

<!-- end of HTTP_IPV6_TRANSLATION_POLICY.md -->
