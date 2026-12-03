<!--
Project: Unfathomably upstream matrix qualification
File: UPSTREAM_MATRIX_RATE_IDENTITY_2026-10-01.md
Purpose: Record source defects exposed while qualifying the upstream-derived FE batch.
Responsibilities: Distinguish bucket identity, proxy trust and operator configuration.
Does not count an unrelated upstream commit as reviewed or close the full matrix.
-->

# Request identity qualification

The preceding search-lifecycle browser checkpoint exposed a forwarded-IP warning
on both backends. Investigation found two source defects and a site policy gap,
not evidence that Caddy had necessarily omitted its forwarding header.

## Source repairs

- Authenticated buckets use the verified local account ID. Missing client-IP
  resolution no longer disables those buckets.
- Explicit parameter-identity buckets also remain enforced without an IP. They
  retain their existing normalized-parameter digest and counter ownership.
- Anonymous IP buckets retain the existing unresolved-proxy guard, rather than
  accidentally throttling every visitor as one proxy address.
- A successfully resolved configured client is marked resolved even if its
  address equals the socket peer. Missing and invalid headers remain unresolved.
- Direct clients still cannot attest their own forwarded headers.

Four focused regressions fail on the original source. All 31 focused tests,
including the normally excluded timing cases, pass on the repaired source.
Formatting, warning-as-error compilation and the existing strict check set are
qualified separately. Strict style cleanup preserves the same bucket digests,
configuration reads and connection construction.

## Durable local client policy

The live nodes trust only Caddy addresses 192.168.250.57, .58 and .59. Their
reserved-hop policy previously also excluded the site's real LAN clients.

A minimal persisted ConfigDB `clients` override admits 192.168.250.0/24 while
excluding all three Caddy addresses. Existing proxy trust, headers and reserved
ranges are unchanged; a broad client range must not accidentally match a proxy
hop, because explicit client matches override reserved/proxy skipping.

The generated nonoverlapping client CIDRs are:

```elixir
[
  "192.168.250.0/27",
  "192.168.250.32/28",
  "192.168.250.48/29",
  "192.168.250.56/32",
  "192.168.250.60/30",
  "192.168.250.64/26",
  "192.168.250.128/25"
]
```

Before persistence, both nodes' source defaults were independently confirmed to
contain the same exact trusted proxies and no ConfigDB override. Config transfer
merges this one subkey with each node's source defaults. Pure live connection
probes confirmed that a trusted chain resolves the LAN client while a direct
LAN client's forged public address is rejected. Restart verification is required
to prove the policy persists; an in-memory change alone is not completion.

## Qualification scope

An explicit four-file Credo configuration retains every existing configured
check; it does not mute status or disable checks. The initial command-line glob
filters did not yield the intended scope. A private upload directory also was
not traversable by the service user, so the scoped configuration is installed
inside the isolated service-owned test tree. Scan counts are checked directly.
See the [Credo configuration and CLI documentation](https://credo.hexdocs.pm/suggest_command.html)
for file-selection options. Failed harness attempts are retained as evidence,
not presented as source defects or successful full-tree qualification.

This is a qualification-discovered follow-up. The broader matrix still requires
patch-level review and reconciliation of its remaining exact-SHA dispositions.

<!-- end of UPSTREAM_MATRIX_RATE_IDENTITY_2026-10-01.md -->
