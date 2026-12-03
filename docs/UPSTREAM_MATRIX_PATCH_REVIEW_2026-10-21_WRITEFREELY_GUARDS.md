# WriteFreely federation guard review

## Upstream snapshot

- Repository: `writefreely/writefreely`
- Branch: `develop`
- Current head: `5d1bc057e86aafb6888bf301376b46ea5e0620e7`
- Security commit merged at head: `b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89`

The change validates the resolved address at connection time, applies the
guard to redirects, caps redirect depth, and rejects IPv6 transition forms
whose embedded IPv4 address is disallowed. It covers 6to4, Teredo, NAT64, and
deprecated IPv4-compatible IPv6 forms. This closes a bypass where checking
only the outer IPv6 address can miss a prohibited IPv4 destination.

## Local disposition

This is a high-priority applicability check, not a no-port finding. Before
changing outbound behavior, map every BE HTTP transport and its DNS resolution
and redirect path. The local policy must also preserve intended Tor `.onion`
traffic and any explicitly trusted private federation peers; WriteFreely's
public-address-only policy cannot be copied wholesale.

No runtime code change has been made from this commit yet. The next action is
to establish whether local requests already pin and validate resolved
addresses, then add an equivalent transition-address guard at the shared
connection boundary if a gap is confirmed. Tests must cover direct IPv4, native
IPv6, 6to4, Teredo, NAT64, IPv4-compatible IPv6, redirects, DNS rebinding, and
the configured Tor path.

## Source

- [WriteFreely IPv6 federation guard](https://github.com/writefreely/writefreely/commit/b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89)
- [Merge at current head](https://github.com/writefreely/writefreely/commit/5d1bc057e86aafb6888bf301376b46ea5e0620e7)
