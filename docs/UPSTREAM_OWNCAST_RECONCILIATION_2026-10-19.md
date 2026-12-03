# Owncast lane reconciliation - 2026-10-19

## Decision

The canonical Owncast compatibility target is `owncast/owncast:0.3.0`. Upstream
v0.2.5 is a real historical release from 2026-04-11; v0.3.0 followed on
2026-09-03. Both tags exist, but only v0.3.0 is the current matrix target.
`0.25` is not an upstream release tag and does not identify a second source
copy. The earlier `0.25` reference was erroneous; the valid historical tag is
`v0.2.5`, while the current matrix target remains `v0.3.0`. Owncast's official
v0.3.0 release notes identify
the release and describe Featured Streams as a directory for featuring other
Owncast streams: <https://github.com/owncast/owncast/releases/tag/v0.3.0>.

The stale 0.2.5 limitation wording recorded in earlier audit notes was copied
forward from an older target and must not be used to characterize the 0.3.0
lane. The current canonical BE and working Pleroma copies agree on the target
and expected limitation: Owncast's native featured-stream network accepts
Owncast peers, so rejecting Unfathomably as a featured Owncast server is an
expected product boundary, not evidence that ordinary ActivityPub federation
is broken.

The wide-runner discrepancy found during this reconciliation belongs to the
separate ActivityRelay/Smithereen lane, not to Owncast. It does not indicate a
second Owncast checkout, source copy, or version target.

## Current artifact identity

The following canonical BE files and corresponding `pleroma/` working-tree
files were compared directly. Each pair has the same SHA-256:

| Artifact | SHA-256 |
| --- | --- |
| `build_scripts/unfathomably-owncast-smoke.sh` | `CE1029A430EF46C6223C3F96ADDCC1DFB4C349CFD0B6E0DABA9EF18C45B29C1C` |
| `build_scripts/unfathomably-owncast-workflow-browser.cjs` | `779EC1372F02A72633DF078915356F91E9E2430330714D72B49677AE7B9FADCF` |
| `test/fixtures/owncast-note-with-attachment.json` | `C8903FFD5A97CF9D1722730EFBE99C922AB009FAA973793A146ECC9D8356835D` |
| `changelog.d/owncast-live-stream-preview.fix` | `F10716998C696272B37594CDF08CDEE2D7C1DF8122F847140A88AFDE9FA02191` |
| `changelog.d/nodeinfo-platform-owncast-preview.fix` | `201D543FCC3DD0528C03F581D54E90AE934411E6ED68BB5F486BD099A59634AE` |

Canonical BE is authoritative. No code copy, Owncast allowlist, or FE change
was needed. The existing stream-discovery and ActivityPub workflows remain
separate from Owncast's Owncast-only featured-stream directory. This pass
reconciled source identity and recorded the decision; it did not rerun the
smoke lane or claim new runtime qualification.

This decision supersedes all earlier notes that leave Owncast reconciliation
or its allowlist pending.
