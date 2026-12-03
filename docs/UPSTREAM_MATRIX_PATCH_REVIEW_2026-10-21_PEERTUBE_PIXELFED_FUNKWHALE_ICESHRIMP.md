# PeerTube, Pixelfed, Funkwhale, and Iceshrimp.NET Head Review (2026-10-21)

## Refreshed refs

- PeerTube current head: `1e499b13d1ef16d1be2b2707b3e09f750764c43f` (2026-10-16; latest commits are translation updates).
- Pixelfed current head: `b19607f1315b45aead25bc827c5e691a62317894` (2026-10-21).
- Funkwhale `develop`: `09016b286c5ef876d1615b403783d4a8f7afa963` (2026-10-20).
- Iceshrimp.NET current head: `6ec06d40161368f358826e81621e5398a87aa09f` (2026-10-21).

## Patch dispositions

### PeerTube

- `327f6697305026cd7afacb3e50075f2074fa46f8` preserves the original publication timestamp when a video imported as part of a channel synchronization fails and is retried later. It persists an explicit `fromChannelImport` marker so the behavior survives deletion of the channel-sync record. The test verifies a failed early item does not move behind later imports. This is a useful ordering invariant for retryable source ingestion; no local source-import code change is made without confirming whether retries currently rewrite source publication times.
- `f780e64289aaf5546cdd5e9c0d0ca4df3e37f528` adds PostgreSQL secondaries support; deployment-specific and not a federation behavior port.
- `8788b1ad5a1409871bd26224f741b737165dc809` fixes an RTMP stream-id-zero crash; it is not applicable to our ActivityPub surface.
- `5a497906d73a8d7b2f733c4062ea5fe737df610c` makes scheduled live streams configurable in browse results; potentially useful as a product discovery choice, but no equivalent FE control was established.
- `172d446209c941e4c29b18df6173cc8ea704c45e` begins a PeerTube-specific filtering feature; its larger workflow is not yet reviewed here.

### Pixelfed

- Recent Caddy changes set `max_header_size 128KiB` on both configured HTTP and HTTPS listeners, and follow the configured listener ports rather than assuming defaults. This is a proxy-level resource boundary, not an ActivityPub application patch. It should only be considered for our Caddy nodes after checking their current limits and header requirements; no production proxy config is changed here.
- Other sampled commits are container and lockfile maintenance.

### Funkwhale

- `cf59a66aec5071d6fbc7a2fd379792f84e3b8b62` validates requested OAuth scopes against the authenticated user's permissions (or the anonymous scope allowlist) when registering an app. Its tests reject unknown, privileged, wildcard, and empty scopes.
- The same patch adds a migration deleting existing applications with instance/report scopes owned by non-superusers. The issuance-time validation is a strong least-privilege pattern; the destructive cleanup migration is not copied without a local inventory and an explicitly reversible remediation plan.

### Iceshrimp.NET

- Current head updates CA certificates in container build stages. A recent repository entry, `c1b96a76184cff6cd1d3a7e546145c66d8638dbf`, reports a media 404 fix for instances migrated from Iceshrimp-JS: add the object-storage prefix only when the stored access key does not already contain it. This directly resembles a legacy-media-path compatibility risk, but the source patch endpoint returned a sign-in page in this pass. Treat the commit as a high-priority open review candidate, not a fully reviewed or ported fix.

## Result and next action

No runtime source or deployment change is made in this batch. The highest-value local mapping candidates are OAuth scope enforcement at token/app creation and publication-time preservation across retryable source imports. The Iceshrimp.NET media-prefix behavior remains open until its exact patch can be retrieved and compared with local media key generation and proxying. Do not reduce matrix completion counts from these notes until the exact refs are joined to the canonical receipts.
