# Protected Finch requests

Public-only Finch requests validate the final middleware-rewritten URI using
the same request policy as protected Hackney. Direct connections use an admitted
numeric address. The original Host, TLS hostname, certificate trust policy and
Tesla response URL remain tied to the origin, not the numeric transport address.
Unix sockets and caller-supplied pool tags cannot bypass public admission.

Direct pools are isolated by origin, numeric destination and connection/TLS
profile. There are at most 512 protected pools and 2048 active leases. Idle
pools expire after 60 seconds; saturation returns a typed error rather than
discarding active streams. Streaming responses retain their lease through
completion or cancellation. Owner death releases abandoned leases. Independent
pool watchers also reap a killed manager's pools; boot-specific tags prevent
them from closing replacement pools.
Failed pool retirement retains its capacity accounting; an orphan watcher retries
the same old boot-tagged pool rather than forgetting a still-running resource.
New pools must register before request dispatch. Readiness uses the caller's
pool timeout, capped at five seconds (also for infinity), without replaying a
request or resolving the pinned destination again.

## Proxies and Tor

Mint's forward HTTP proxy mode cannot pin the origin while retaining the
original virtual host, and it does not implement SOCKS routing. Protected Finch
requests requiring these routes explicitly use the shared protected Hackney
proxy transport, including its numeric CONNECT, SOCKS and approved onion policy.
They never silently bypass a configured proxy or retry a refused proxy directly.
Streaming remains incremental rather than buffering the complete response.
Trusted non-public-only requests retain the configured stock adapter behavior.
The shared HTTP proxy-policy middleware still rejects malformed effective
routes and failed global proxy parsing before adapter dispatch. It preserves
supported URL options for protected Finch's guarded proxy route; it does not
silently convert unsupported global configuration into a direct connection.

## Qualification boundary

The focused regressions distinguish real zero-TTL rebinding negatives from
transport-injected positive tests against owned TCP/TLS/proxy peers. The latter
assert the dial argument is the admitted public IP before mapping it to an
owned loopback listener; URI admission still uses the real DNS fixture. Pool
lifecycle tests exercise the actual Finch pool supervisor without network
requests. Owned TLS peers also exercise negotiated and dedicated HTTP/2,
streaming lease release, and hostname/CA rejection. Dedicated HTTP/2 exposes
handshake failures as pool unavailability, so the negative tests additionally
require the actual TLS transport rejection rather than accepting any error.
The focused suite passes 149 cases, including actual redirect responses across
Gun, Hackney and Finch, fresh DNS admission between hops, finite redirect budgets,
and unchanged direct retry and streaming-lease behavior. It does not replace
full interoperability, browser soaks or the complete dependency security review.

<!-- end of FINCH_PUBLIC_TRANSPORT.md -->
