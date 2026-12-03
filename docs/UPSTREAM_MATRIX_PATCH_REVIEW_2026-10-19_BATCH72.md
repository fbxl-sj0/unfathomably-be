# Upstream matrix patch review, Batch 72

## Fedify, current seven-day source window

Reviewed the relevant changes through `756933d07ed0` in
[`fedify-dev/fedify`](https://github.com/fedify-dev/fedify/commit/756933d07ed0).

### Already covered locally

- Fedify now rejects WebFinger JSON arrays and literal `null`. Unfathomably's
  parser already requires a decoded map, and
  `web_finger_remote_json_shape_test.exs` covers `null`, arrays, numbers, and
  strings. No duplicate patch is needed.
- Fedify's actorless inbox authentication work overlaps the existing
  FEP-7aa9 FeatureRequest path. Unfathomably requires a verified signer and
  constrains the activity ID to that signer's origin; no new behavior was
  selected from this change.

### Reviewed, no direct port selected

- Fedify now snapshots the exact JSON-LD contexts used to authenticate an
  activity and processes it inline if the context interpretation cannot be
  replayed by a queue worker. This is a distinct queue/JSON-LD architecture.
  Unfathomably authenticates the inbox request before enqueueing the raw
  ActivityStreams map and does not queue Fedify-style expanded views. Do not
  introduce synchronous fallback processing without a concrete local
  signature-reinterpretation defect; retain this as an architectural review
  item when changing the inbox authentication boundary.
- WebFinger diagnostic return types and TypeScript overload corrections are
  SDK API design changes with no direct backend equivalent. They do not justify
  changing Unfathomably's established resolver result contract.

## Ghost ActivityPub

Reviewed the `TryGhost/ActivityPub` change
[`5ca756436a3f`](https://github.com/TryGhost/ActivityPub/commit/5ca756436a3f),
which adds outbound account Move support, including same-instance follower
migration and remote Move delivery. Unfathomably already migrates local follows
through the `move_following` background operation and handles Move delivery to
remote followers. No additional implementation was selected. Ghost core's
Stripe-secret logging fix is specific to its payment integration and has no
matching credential path in this backend.

## Scope status

This batch closes the reviewed Fedify/Ghost commit findings listed above. The
52-source-backed-lane audit remains in progress; this is not a completion
claim. No tests, build, lint, or deployment were run in this batch.
