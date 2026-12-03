# Federation matrix patch review, batch 15

Date: 2026-10-19

Project: Gancio (`les/gancio` on Framagit)

This batch refreshes one previously unrefreshed source head. The repository API
reported `f5fab326ead2826a669f4a5b37a2f8ca5510a610` as the main-branch head on
2026-10-19. The head refresh is not a review of every Gancio commit in 2026.

## Patch-reviewed commits

- `ea03156de13a74bbb8cb77c5ffa9e343a98ecc20`, private event metadata for API
  clients and plugins. The feature stores owner-controlled key/value data,
  applies input and per-event key limits, and keeps the values out of user
  displays, exports, and federation. This is useful to Gancio plugins that
  synchronize imported events, but no equivalent local event-source metadata
  use case was established in this review. Do not copy data into ActivityPub
  objects or expose a generic metadata API without a concrete consumer and
  authorization model. No port selected.
- `79765258b1bd7989a701944a6c8df2b283e2c74f`, resolve the application actor
  URL through a function instead of a module-load constant. Gancio derives its
  relay actor URL from runtime public settings. Unfathomably's actor identifiers
  are canonical ActivityPub identities, not merely a live setting value; no
  matching stale-URL defect was found. No port selected.
- `f1ab546a407c047d8a6878a6550d04e46c35f720`, include the event-list-affecting
  settings timestamps when evaluating the events endpoint cache. This is a
  sound invalidation pattern for Gancio's configuration-dependent homepage
  event list. The local event and API paths inspected do not expose the same
  cache-validation flow or setting-dependent collection, so this was not
  mechanically transplanted.
- The same `f1ab...` patch makes ActivityPub `Place.name` optional. Local event
  rendering already reads the location name without requiring it, and the
  inspected paths showed no validator that rejects a Place lacking `name`.
  No confirmed interoperability defect or justified change was found.

## Disposition

Three implementation commits received patch-level review. No source change was
selected from this batch. The existing matrix behavior lane remains tested by
its separate federation harness; this source review does not claim a new live
Gancio federation test.

Primary sources:

- https://framagit.org/les/gancio/-/commits/main
- https://framagit.org/les/gancio/-/commit/ea03156de13a74bbb8cb77c5ffa9e343a98ecc20
- https://framagit.org/les/gancio/-/commit/79765258b1bd7989a701944a6c8df2b283e2c74f
- https://framagit.org/les/gancio/-/commit/f1ab546a407c047d8a6878a6550d04e46c35f720

<!-- end of batch 15 -->
