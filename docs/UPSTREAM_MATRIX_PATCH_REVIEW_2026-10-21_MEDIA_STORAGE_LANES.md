# Upstream Matrix Patch Review: Media and Storage Lanes

Reviewed on 2026-10-21 against the current upstream refs below. This receipt
records patch-level findings and port decisions. It does not claim that the
full matrix has been reconciled against predecessor-head receipts.

## PeerTube

Repository: `Chocobozzz/PeerTube`

Observed head: `1e499b13d1ef16d1be2b2707b3e09f750764c43f`.

- `86bf7f4f4285dc8b2074bce4c934400111494fd4` changes secondary processes to
  serve from object storage and return `421` for primary-only requests so the
  reverse proxy can replay them on the primary. It also introduces a shared
  object-storage cache for remote files, which secondaries can serve without
  reading the primary's filesystem. This is a coherent HA storage model, but
  it is not a direct match for Unfathomably's local-media replication design.
- `aeace7e4cac53340e044daea6f6892ffcd4903c7` expands the object-storage
  sections and adds storage-pruner boundary checks. The transferable safety
  property is to reject destructive pruning when configured bucket prefixes
  overlap. This still requires an exact mapping to Unfathomably's storage
  configuration and janitor before porting.
- `341818e2ed0744ad144857259c379481a8d70005` preserves declared stereo-3D
  packing through transcoding. Unfathomably does not transcode federated video
  in this path, so no source port is justified here.
- `9cee7f9bef5f9af896d1d8bff856bf7be2874265` clarifies that podcast-optimized
  audio is stored with web-video files. This is a useful reminder that video
  storage classes may contain audio-only resources, but no directly equivalent
  storage migration was identified in this review.

## snac2

Repository: `grunfink/snac2`

Observed head: `b987757ecfdba0346a4f3b80c6f19175ead8d916`.

- The current head removes the earlier PeerTube `video/mp4` attachment import
  attempt. The intermediate fix checked that `href` was a string, but the
  subsequent removal means this behavior is not adopted without broader
  interop evidence.
- `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` replaces `atoi` with the
  project's numeric accessor when reading poll-choice indexes. This is a
  typed-input robustness improvement; no local counterpart was established in
  this batch.
- `eada63b66f00a376424c2ff55918e028d5c870ec` purges aged incomplete token
  records. snac2's file-backed token store differs from Unfathomably's
  database-backed OAuth state, so this is not directly portable.

## Streams

Repository: `streams/streams`

Observed head: `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`, dated 2026-08-14.
No newer commit appeared in the current repository API result.

- `372e6bf16dab499964ddee7948b025c91d4e9c5b` adds the Data Integrity security
  context to compact Follow and Accept activities. This warrants a targeted
  check against Unfathomably's outgoing LD-signature activity contexts before
  any port.
- `ed1345a0d16a9d5da208a80b9dcbe89cfd95663b` adds conversation-target
  handling for string targets and compares context URIs after removing query
  and fragment components. This needs a local group/thread semantics review.
- `a50269e5271b769485dea3a010618a53f7a38261` stores the incoming Follow
  activity when reconnecting and restores peer permissions. This is
  platform-specific relationship state and was not copied without checking
  local follow lifecycle invariants.

## Manyfold and Forgejo cross-checks

- Manyfold's current work includes sanitized Markdown/plain-text renderers,
  hiding edit actions when no compatible handler exists, and configurable
  model-render sizes. Its capability-gated actions are already reflected in
  the FE's native model preview affordances; server-side render resolution is
  not directly applicable to the browser-only STL/OBJ preview.
- Forgejo's current functional changes include pull-request review-thread
  replies and Git LFS serving/UI changes. These are Forgejo-specific workflows;
  a commit-title screen of the selected recent changes surfaced no obvious
  ActivityPub or ForgeFed wire change; those commits were not patch-reviewed in
  this batch.

## Local change and accounting

- The FE's manual-redirect handling in `native-model-viewer.tsx` was corrected
  so opaque redirects are reported as a preview restriction before status 0
  can be misreported as an HTTP error. The FE changelog records this change.
- The canonical BE eMudhra TLS security changelog entry was preserved.
- No backend source port was made in this batch. The PeerTube prune guard,
  Streams security context, and Streams conversation target are candidates for
  targeted source mapping, not completed changes.
- No tests, lint, builds, or deployment were run. The FE change remains
  unqualified.
- Matrix totals remain unchanged until the reviewed commits are joined to
  exact predecessor heads in the canonical matrix index.
