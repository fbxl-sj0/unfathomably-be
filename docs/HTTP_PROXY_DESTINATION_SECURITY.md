# Outbound HTTP proxy destination security

Federation, media and preview URLs are untrusted inputs. Their initial URL and
each redirect must pass the outbound public-address policy. For Gun, every new
connection resolves all address families, rejects unsafe answers and connects
to a validated numeric address. Reusing an already established protected socket
does not require resolving the origin again.

## HTTP proxies

HTTP requests validate effective proxy configuration before connection-pool
checkout, including trusted pools and requests that disable redirect following.
A failed legacy proxy parse is an `invalid_proxy_configuration` error, not
permission to connect directly. Unsupported transport types, invalid addresses
and out-of-range ports are rejected without exposing credentials in warnings.

Gun's effective proxy options are socket tuples. Guarded Hackney and protected
Finch proxy paths retain their supported URL options. Legacy Gun/Finch global
configuration still uses `host:port` or a supported SOCKS tuple; an unsupported
URL configuration is rejected rather than silently ignored. Explicit caller
proxy overrides remain explicit, including deliberate `false` or `nil` values.
These checks do not replace each adapter's socket, TLS and proxy-authentication
guards or claim to validate arbitrary clients outside `Pleroma.HTTP`.

Protected HTTP and HTTPS requests use CONNECT to the validated destination IP.
HTTP then runs inside a plain TCP tunnel; HTTPS uses verified TLS inside its
tunnel. The origin Host remains the original URI authority, and HTTPS retains
its original SNI and certificate hostname checks. Proxy credentials belong to
CONNECT, not the origin request.
Numeric IPv6 CONNECT destinations include authority brackets; direct and SOCKS
connections retain their validated IP tuples rather than formatted hostnames.

Plain HTTP must not fall back to an absolute-form hostname request when CONNECT
is refused. That would allow the proxy to resolve the name again and discard
the address decision made by the application. Replacing only the absolute-form
hostname with an IP is not sufficient either: an HTTP proxy may rebuild Host
from that request target, breaking virtual hosting.

Operators using an HTTP proxy must permit CONNECT to port 80 as well as the
HTTPS ports their peers require. Use explicit destination-port policy rather
than an unrestricted CONNECT allowance. A refusal remains an ordinary transport
error; it does not bypass the proxy or retry with weaker destination policy.
Trusted, non-public-only HTTP callers retain ordinary forward-proxy behavior.

Pooled Gun proxy workers retire after a disconnect rather than reusing a
reconnected socket without its established tunnel. Their unused automatic
reconnect attempts are disabled; direct pooled and raw Gun retry policy is
unchanged. Completed responses declaring `Connection: close` retire their route
before the next request can check it out. Streaming leases are not retired
before consumption, and this policy does not replay requests.

Owned wire tests exercise valid redirects, fresh public-to-private DNS answers
between hops, a six-response redirect budget, original Host, and disabled
redirect following through Gun, Hackney and Finch. The finite proxy fixture
also counts accepted sockets, detecting unused reconnects instead of simply
granting an unlimited pool of fixture connections.

## SOCKS, Tor and other adapters

Public Internet destinations through SOCKS use the validated numeric address.
The explicit loopback Tor SOCKS route intentionally preserves onion names for
proxy-side resolution. This does not permit private Internet addresses.

Protected Hackney requests require Hackney 4.8.5 or newer. A final request hook
pins the parsed connection host after other middleware, while retaining the
original Host, verified TLS identity, path and response URL. The raw media client
uses the same hook. Protected pools are separate from trusted callers; TLS pool
keys also include the original SNI and trust configuration. Native redirects
remain disabled so each redirect is admitted by the outer request layer.

Explicit proxy settings and environment proxy/NO_PROXY policy are evaluated
against the original host before it is pinned. Domain exclusions match whole
labels, not arbitrary trailing substrings. HTTP proxies use numeric CONNECT;
SOCKS receives numeric public addresses or an approved onion name. Refused
tunnels never fall back to direct or forward-proxy delivery.

Middleware URL checks alone do not prove socket pinning. Protected Finch now
uses numeric direct connections with origin/trust-isolated bounded pools and
the shared guarded Hackney transport for proxy and Tor routes. See
[protected Finch requests](FINCH_PUBLIC_TRANSPORT.md) for lifecycle limits and
the owned-socket qualification boundary. The broader adapter/security audit
remains open; these notes are not universal outbound-request acceptance.

<!-- end of HTTP_PROXY_DESTINATION_SECURITY.md -->
