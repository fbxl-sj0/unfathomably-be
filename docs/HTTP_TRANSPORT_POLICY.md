<!-- Unfathomably: HTTP_TRANSPORT_POLICY.md
     Purpose: Explain existing Gun transport controls and their security limits.
     This document does not configure relays, proxies or production networking. -->
# Outbound HTTP transport policy

The Gun adapter already accepts explicit protocol and TCP options. Prefer those
existing controls to adding protocol-specific global switches:

```elixir
config :pleroma, :http,
  adapter: [protocols: [:http], tcp_opts: [:inet6]]
```

This example forces HTTP/1.1 and IPv6. Use it only when the host actually has IPv6
connectivity and the intended peers have IPv6 addresses. Defaults remain
unchanged; a forced family with no matching address fails normally rather than
silently falling back. Individual callers can supply these same adapter options
without changing unrelated requests.

Public-only requests check every A and AAAA answer before selecting the requested
family. A public IPv6 answer does not make a hostname with a private IPv4 answer
safe. Certificate verification, hostname checks and exact private-host allowlists
remain independent of these transport controls.

With a proxy, `tcp_opts` configures the socket to that proxy, not its destination.
The destination protocol preference survives HTTP CONNECT and SOCKS tunneling.
Gun protocol tuples retain their per-protocol settings. HTTP CONNECT uses an
HTTP/1.1 proxy hop even when the destination negotiates HTTP/2. Tor onion names
remain resolved by the configured local SOCKS proxy rather than public DNS.

Connection pooling already distinguishes protocol, TCP and proxy options, so a
request with different transport policy cannot borrow a differently configured
connection. These controls do not change remote object identity or grant access
to private addresses.

Public-only validation also has a distinct pool route. A request requiring
public-address validation cannot reuse a connection opened under a trusted or
private-address policy. Unset and false values retain the same historical cache
key, avoiding duplicate trusted connections. Protected requests still reuse
other protected connections with matching transport options.

Connection workers remove their pending route and hand their startup failure
to the creating caller before exiting. This preserves policy and connection errors even when a worker exits
before the caller installs its monitor; the caller also flushes that monitor
after receiving the result.

Peer comparison: snac2 commits `de7ca50ba5dc33b1c6d4328d44e59a2eb13adc65`
and `ff95618e05360d9b85998ac5d7dcf83750e6c578` motivated checks of the native
transport path. Their libcurl implementation is not copied into Gun.

<!-- end of HTTP_TRANSPORT_POLICY.md -->
