# Native Workflow Runtime Audit: 2026-08-29

This ledger records the clean stock-peer runtime pass for Unfathomably's
specialized federation surfaces. A lane is not considered complete merely
because an ActivityStreams document crossed an inbox. The audit requires:

1. wire compatibility;
2. native state in the stock peer application;
3. a browser workflow using the natural instrument for the object; and
4. lifecycle coverage, including streaming, edits, errors, retries, deletes,
   and concurrency where the stock peer exposes those operations.

The browser layer uses ordinary controls. Examples include a graphical chess
board, a book shelf and progress control, a calendar event editor, a photo
picker and lightbox, a video uploader and player, a route map with GPX import,
a rotatable 3D model preview, and project and issue workspaces. ActivityPub
identifiers, move notation, and raw object fields remain implementation details.

## Results

| Platform | Wire | Stock application state | Human workflow | Lifecycle | Notes |
| --- | --- | --- | --- | --- | --- |
| ActivityPods | passed | passed | passed | passed | Pod-backed object workflow and cleanup passed. |
| BookWyrm | passed | passed | passed | passed | Discovery, shelves, progress, reviews, and removal passed without shelf-change timeline spam. |
| Castling.club | passed | passed | passed | passed | Clickable and draggable board, legal targets, promotion choice, stale-state guard, and live opponent moves passed without notation entry. |
| Bonfire ValueFlows | failed | failed | passed | not tested | Stock Bonfire lacks required GraphQL/AP modules, cannot originate Proposal, and cannot safely apply the tested terminal update. |
| Flohmarkt | passed | passed | passed | passed | Photo listing, private save, seller conversation, remote item state, and cleanup passed. |
| ForgeFed / Forgejo | failed | failed | passed | local lifecycle passed | Stock Forgejo 16.0.3 rejects `unfathomably-be` through its peer-software allowlist before Repository import. Local project and issue create, resolve, reopen, stream, and delete workflows passed. |
| Funkwhale | passed | passed | passed | passed | Library selection, audio upload, metadata edit, playback, favourite boundary, and deletion passed. |
| Gancio | passed | passed | passed | passed | Calendar event creation, time and place, discussion, ICS, updates, and deletion passed. |
| Ghost | passed | passed | passed | passed | Article publication and deletion passed, including four repeated Create and Delete deliveries without duplicate state or resurrection. |
| Manyfold | passed | passed | passed | passed | File inspection, click-to-load 3D preview, rotate/zoom, print tracking, stock model state, and cleanup passed. |
| Mobilizon | passed | passed | passed | passed | Group event creation, place/time, RSVP and discussion surfaces, update, and deletion passed. |
| Mutual aid | passed | passed | passed | passed | Plain-language offer/request, private save, participant response, state transition, and deletion passed. |
| NeoDB | passed | passed | passed | passed | Catalogue discovery, private list/rating, deliberate review, concurrent-state recovery, and stock state passed. |
| Owncast | passed | passed | passed | passed | Local player, live/offline lifecycle, reactions, retries, and concurrency passed; local broadcast origination remains unavailable without an ingest server. |
| PeerTube | passed | passed | passed | passed | Channel follow, video upload/edit/player, bidirectional comments, reactions, streaming, retry, concurrency, and deletion passed. |
| Pixelfed | passed | passed | passed | passed | Photo upload/edit/lightbox, media visibility, replies, reactions, retry, concurrency, and deletion passed. Stock Pixelfed does not decrement its counter after an accepted remote Undo Like. |
| Wanderer | passed | passed | passed | passed | GPX upload, local map/download, private tracking, controlled metadata edit, stock Trail state, retry, concurrency, and deletion passed. |

## Interpretation

Fifteen of seventeen lanes passed all four required layers. Bonfire and Forgejo
remain explicit failed stock-peer boundaries, not Unfathomably compatibility
claims. Owncast's receiving and interaction workflow passes, while creating a
live broadcast remains correctly unavailable until an operator supplies an
ingest service.

The matrix should continue to fail when a visible control does not produce the
selected value, when the stock peer has no native state, or when a lifecycle
operation cannot be proved. Unsupported stock behavior must be named at the
individual operation level rather than collapsed into federation noise.

<!-- end of NATIVE_WORKFLOW_RUNTIME_AUDIT_2026-08-29.md -->
