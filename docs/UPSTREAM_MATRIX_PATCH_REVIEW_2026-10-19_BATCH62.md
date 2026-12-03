# Matrix Patch Review Batch 62: Owncast Version and Source Reconciliation

## Disposition: closed

The canonical Owncast matrix target is the official `owncast/owncast:0.3.0`
release. The official release history contains `v0.2.5` and `v0.3.0`; it does
not contain a `0.25` release or tag. A bare `0.25` label is therefore an
incorrect version reference, not a second valid checkout or Docker image. The
real `v0.2.5` release is historical and is not the matrix target.

The choice of `v0.3.0` is intentional: that release adds featured streams,
which are part of the behavior covered by the Owncast lane. Stock Owncast only
features other Owncast servers, so the lane must report that Unfathomably
cannot originate an Owncast broadcast or be featured as an Owncast server.

## Reconciled artifacts

The working-tree and canonical BE copies are byte-identical for both Owncast
harness files:

| Artifact | SHA-256 |
| --- | --- |
| `build_scripts/unfathomably-owncast-smoke.sh` | `CE1029A430EF46C6223C3F96ADDCC1DFB4C349CFD0B6E0DABA9EF18C45B29C1C` |
| `build_scripts/unfathomably-owncast-workflow-browser.cjs` | `779EC1372F02A72633DF078915356F91E9E2430330714D72B49677AE7B9FADCF` |

Both smoke scripts explicitly default to `owncast/owncast:0.3.0`. No source
copy, version-pin, or allowlist change is required. This closes the version
identity and source-reconciliation question; it does not claim that the
Owncast smoke lane was rerun or newly qualified in this batch.

This disposition supersedes earlier audit wording that called `0.25` an
ambiguous shorthand for `v0.2.5`. Do not use `0.25` as an Owncast version. The
only relevant historical version is `v0.2.5`, and the matrix target remains
`v0.3.0`.

## Primary evidence

- [Official Owncast v0.2.5 release](https://github.com/owncast/owncast/releases/tag/v0.2.5)
- [Official Owncast v0.3.0 release](https://github.com/owncast/owncast/releases/tag/v0.3.0)
- [Official Owncast release list](https://github.com/owncast/owncast/releases)
