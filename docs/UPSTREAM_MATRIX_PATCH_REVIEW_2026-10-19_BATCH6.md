# Upstream Matrix Patch Review - 2026-10-19, Batch 6

## Scope and accounting

This batch reviews six unique upstream commits from the current matrix source
heads. The matrix remains 52 behavior lanes and 53 source-census entries; the
FediGroups source-to-lane mapping is still unresolved. This is not a complete
patch review of the matrix.

## Findings and dispositions

- **Gancio, `f1ab546a407c047d8a6878a6550d04e46c35f720`:** its ActivityStreams
  location schema accepts `Place` objects without a `name`. The local
  `PlaceValidator` required both `type` and `name`, despite the event validator
  treating coordinates or an address as sufficient location data. Changed the
  local validator to require only `type` and added coverage for an unnamed
  physical place paired with a `VirtualLocation`.
- **Gancio, `ea03156de13a74bbb8cb77c5ffa9e343a98ecc20`:** adds private event
  metadata for Gancio plugins and API clients, explicitly excluded from the
  public UI and federation. This is platform-local plugin state, not a missing
  ActivityPub field, so no wire or frontend change was selected.
- **Gancio, `79765258b1bd7989a701944a6c8df2b283e2c74f`:** replaces module-load
  application-actor URI constants with runtime accessors. The local actor-ID
  lifecycle has not been traced sufficiently to claim parity or a defect; keep
  this as an open follow-up rather than copying the change speculatively.
- **Gancio, `3c39831f884261ae443b7fa5aeaf3f16c68ea2b1`:** changes Zod default
  evaluation and query typing, which are specific to Gancio's TypeScript API
  layer. No equivalent code change was selected.
- **WriteFreely, `5d1bc057e86aafb6888bf301376b46ea5e0620e7`:** rejects private
  IPv4 destinations hidden in IPv6 transition addresses and checks outbound
  destinations across redirects. The local public-address policy already
  rejects 6to4, Teredo, and unsafe NAT64 mappings; `ipv6_translation_policy`
  tests cover these ranges. No duplicate fix was added.
- **WordPress ActivityPub, `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1`:** builds
  excerpts from a WordPress-specific cloned teaser so `<!--more-->` is respected
  on permalink requests and Details block titles survive excerpt filtering.
  Local `summary` is the content-warning field, not a generated excerpt, so
  there is no matching behavior to port.

The Pixelfed Redis timeline-score repair was already dispositioned in the prior
source-refresh note and is not counted again in this batch.

## Qualification and remaining work

- The Gancio location regression is implemented in the canonical BE source and
  covered by a focused test, but the test has not been run in this batch.
- No FE files changed. No deployment was attempted; the protected live
  migration boundary remains untouched.
- Continue with unique unresolved source heads, trace Gancio's runtime actor-ID
  behavior locally, refresh non-GitHub forge heads where API access is still
  incomplete, and keep the FediGroups source mapping explicit.

## Accounting correction from canonical audit receipts (2026-10-19)

The earlier batch count is superseded by this reconciliation. WordPress ActivityPub `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1` was already reviewed in `UPSTREAM_FEDERATION_MATRIX_DELTA_AUDIT_2026-10-19.md`; WriteFreely `5d1bc057e86aafb6888bf301376b46ea5e0620e7` and Gancio dynamic actor-ID `79765258b1bd7989a701944a6c8df2b283e2c74f` were already in earlier receipts; Pixelfed was explicitly excluded as a repeat. The only newly reviewed Gancio patches in batch 6 are `ea03156de13a74bbb8c77c5ffa9e343a98ecc20`, `f1ab546a407c047d8a6878a6550d04e46c35f720`, and `3c39831f884261ae443b7fa5aeaf3f16c68ea2b1`. Only the optional Place-name validation gap led to code; the other two are Gancio plugin/Zod-specific. Gancio's current Oct. 19 head is `f5fab326ead2826a669f4a5b37a2f8ca5510a610`.
