# Upstream matrix patch review, 2026-10-19, batch 25

## Scope

Reviewed the current Fedify and Ghost ActivityPub service heads and their
behavior-bearing changes visible in the October 12-19, 2026 window. This is a
focused patch review, not a complete review of either repository history or the
52-lane matrix.

## Current heads

- Fedify: `756933d07ed00530bfadf73e176563dcdeb4a7ed`, observed October 17,
  2026. [Commit](https://github.com/fedify-dev/fedify/commit/756933d07ed00530bfadf73e176563dcdeb4a7ed)
- Ghost ActivityPub: `774a9c78a780e4415891aa931788730e68cd4371`, observed
  October 19, 2026. [Commit](https://github.com/TryGhost/ActivityPub/commit/774a9c78a780e4415891aa931788730e68cd4371)

## Fedify findings

- Fedify's October 17 inbox-authentication work separates authenticated
  principals from an activity's claimed `actor`. Actorless FEP-7aa9
  `FeatureRequest` activities are accepted only when a principal is
  authenticated, the activity ID has that principal's origin, and the handler
  independently authorizes the request against the collection fetched by its
  ID. An embedded collection or caller-supplied resolved object is not trusted
  to establish ownership.
- The same change retains the verified JSON-LD interpretation and its
  authentication evidence in queued inbox messages, so retries do not refetch
  mutable remote contexts and reinterpret a body after it was authenticated.
  Queue payloads that exceed the supported message size or cannot retain their
  context dependencies are processed immediately rather than silently losing
  the activity. Queued workers also apply the configured idempotency strategy.
- Fedify's October 1 release notes also document a cap on HTTP signatures
  checked per request, bounded document-loader time and error-body reads,
  expiring key/spec cache entries, and stricter proof-option validation. These
  are useful resource-bound and authentication-integrity patterns, not proof
  that the local implementation has the same defect.
- Recent WebFinger commits reject JSON array and literal-null response bodies
  and add typed diagnostics. These were subject-screened; no local parser gap
  was established in this pass.
- No local source change is selected here. The previously identified local
  actor/key-document ownership and inbox authenticity comparisons remain open;
  before treating them as covered, compare exact requested actor ID binding,
  cache invalidation after owner-check changes, embedded-object provenance,
  signature-count bounds, and queued retry interpretation against the current
  local paths. Do not apply a blanket same-host rule: separate key documents
  and multi-key actors are supported interoperability cases.

Primary references: [Fedify inbox-authentication change](https://github.com/fedify-dev/fedify/commit/756933d07ed00530bfadf73e176563dcdeb4a7ed),
[Fedify 2.4.0 release notes](https://github.com/fedify-dev/fedify/releases/tag/2.4.0).

## Ghost ActivityPub finding

- Ghost's October 14 `Move` change adds an owner-only account migration
  workflow: validate a destination handle, resolve and authorize the target,
  require the target to alias the old actor, reject self-moves and conflicting
  in-progress moves, persist migration state, advertise `alsoKnownAs` and
  `movedTo`, and deliver the outbound `Move`. The delivery queue explicitly
  handles `Move` while suppressing delivery to internal Ghost inboxes.
- This is a valuable end-to-end workflow pattern: a federation verb is not
  complete without authenticated UI/API initiation, reciprocal alias proof,
  observable state, idempotent conflict behavior, and queue routing. No local
  code change is selected because this pass did not establish a missing local
  Move workflow or qualify its existing behavior.

Primary reference: [Ghost ActivityPub outbound Move change](https://github.com/TryGhost/ActivityPub/commit/5ca756436a3f20ef87e9ce33f761b7ebcc684c73).

## Disposition and boundaries

- Two distinct current heads were refreshed in this batch. Aggregate matrix
  progress is intentionally not incremented here: prior batch notes contain
  overlapping source heads and inconsistent counters, so a unique-head
  reconciliation is required before publishing a total.
- No BE/FE runtime source, changelog, database, dump, live service, guardian,
  timeout, or supervisor state was changed. No tests or deployment were run.
- Next: reconcile all recorded head hashes against the 52 resolved source
  entries, then test the local actor-document binding and queued-authentication
  invariants before deciding whether a code repair is justified.
