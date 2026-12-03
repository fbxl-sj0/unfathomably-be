# Fedify context replayability review - 2026-10-18

Fedify's current head includes
[`ae36326`](https://github.com/fedify-dev/fedify/commit/ae36326a317b3782fcc80497610dadcbecab9ffe),
which fixes verified-activity snapshots when `jsonld.js` resolves a context
document's linked context from its shared cache. It also resolves references
relative to the requested context URL, matching the JSON-LD loader behavior.
Without recording the linked `contextUrl`, a snapshot could be marked
replayable even though a worker in another process could not reconstruct it.

No corresponding remote-context loader exists in Unfathomably's bounded
DataIntegrityProof path. That verifier uses local JCS processing, enforces the
signed context as an ordered prefix, and explicitly avoids dereferencing proof
URLs or JSON-LD contexts. Outbound documents embed the local LitePub context.
Copying Fedify's linked-context handling would introduce an unnecessary
remote-fetch surface rather than repair an existing failure path, so no code
change was made.

This is a patch-level disposition for the context-replayability change, not a
review of every commit in Fedify or closure of the wider matrix audit.
