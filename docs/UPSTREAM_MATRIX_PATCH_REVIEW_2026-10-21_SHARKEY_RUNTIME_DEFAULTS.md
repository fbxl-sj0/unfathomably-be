# Sharkey head review, 2026-10-21

## Reviewed upstream state

- Official repository: `TransFem-org/Sharkey` on `activitypub.software`.
- Current `develop` head: `752a392d`, a Node 26 build/runtime update (2026-10-14).
- Recent behavior and operations changes inspected: Node 26 dependency/toolchain alignment (`08ae3bf2`), an `https.Agent` type declaration fix (`98afbd3c`), loopback as the default listener (`fea1c535`), and optional HTTP/2 support (`7673f482`).

## Unfathomably disposition

No code change selected. The Node type and runtime changes are stack-specific. Sharkey's loopback default reduces exposure when the reverse proxy shares the host, but Unfathomably's active-active BE nodes are reached over the private network by separate Caddy nodes; silently changing the listener default would break that deployment. Caddy already terminates public HTTP/2, so enabling another HTTP/2 hop between proxy and BE is not justified by this patch set.

This was a source review, not a test run. No FE change, BE behavior change, or deployment was made for this lane.
