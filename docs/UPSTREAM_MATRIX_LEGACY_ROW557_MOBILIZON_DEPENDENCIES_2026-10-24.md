# Legacy matrix row 557: Mobilizon dependency owner reconciliation

Date: 2026-10-24

Scope: Reconcile kaihuri/mobilizon@121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a against the current canonical BE and FE dependency owners. This is a dependency-only disposition; no package or source change is made.

## Peer update

The [official Mobilizon commit](https://framagit.org/kaihuri/mobilizon/-/commit/121ee2b7a4d274bd1fa4b2b560c137b687b4ee4a) refreshes the Elixir lock entries for h2 0.12.0 to 0.12.3, hackney 4.7.4 to 4.8.1, hpax 1.0.4 to 1.1.0, mint 1.10.0 to 1.10.1, phoenix_template 1.0.4 to 1.1.0, quic 1.8.2 to 2.0.1, tz_world 2.3.0 to 2.5.0, and webtransport 0.4.5 to 0.4.7. Its Vue lock changes @sentry/vue 10 to 11.

## Current canonical owners

Canonical BE mix.lock SHA256: 5EB15159652131AC9E4992A77C0CDD2BAA6E94CA96F486038C72CA83FF0FA03E.

| Package | Peer target | Current canonical resolution |
| --- | --- | --- |
| h2 | 0.12.3 | 0.12.4 |
| hackney | 4.8.1 | absent from mix.lock |
| hpax | 1.1.0 | 1.1.0 |
| mint | 1.10.1 | 1.11.0 |
| phoenix_template | 1.1.0 | 1.1.0 |
| quic | 2.0.1 | 2.1.1 |
| tz_world | 2.5.0 | 2.5.0 |
| webtransport | 0.4.7 | 0.4.8 |

The FE owner is React: package.json and yarn.lock resolve @sentry/browser and @sentry/react at 10.75.3. It does not use @sentry/vue, so the peer's Vue major-version change has no matching FE owner.

## Security and release mapping

- Hex's hpax advisory covers versions >=0.1.1 and <1.0.4; both the peer 1.1.0 and canonical 1.1.0 are outside that affected range: https://hex.pm/packages/hpax/advisories
- Hex's quic advisory covers versions below 1.4.4; the peer 2.0.1 and canonical 2.1.1 are outside that affected range: https://hex.pm/packages/quic/advisories
- Hex lists Mint advisories fixed at 1.10.2 for the September 2026 framing and memory issues. The peer's 1.10.1 is below that fix; canonical 1.11.0 is above it: https://hex.pm/packages/mint/advisories
- Hackney advisories list fixes at 4.0.1 for the affected 4.x issues. The peer 4.8.1 is above that boundary, and Hackney is not resolved in the canonical BE lock: https://hex.pm/packages/hackney/advisories
- The canonical WebTransport 0.4.8 changelog includes fixes beyond peer 0.4.7, including HTTP/2 frame reassembly and flow-control handling: https://hex.pm/packages/webtransport/0.4.8/files/CHANGELOG.md?fallback=default

## Disposition

Current canonical owners already match or exceed the peer targets for every shared BE package. The unresolved Hackney package is not part of the canonical resolved graph, and the Vue SDK change has no FE owner. The row is closed as a reviewed dependency-owner no-port result. This does not certify the full BE or FE release, production build, browser behavior, or live deployment.

No source, dependency lock, product changelog, test, build, or live node changed in this reconciliation.

<!-- end of UPSTREAM_MATRIX_LEGACY_ROW557_MOBILIZON_DEPENDENCIES_2026-10-24.md -->
