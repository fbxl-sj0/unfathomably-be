# Streaming audience and tag-quota native comparison

## Peer evidence

- Discourse `ba74bb404ab4439f5b1f0204e848d62099db8ae1` narrows restricted chat publication to readers who satisfy both category and chat access.
- Pixelfed `626db158a4304b91482cd51d5f1078f53bc3061a` applies the hashtag subscription cap to creation without preventing unfollow at capacity.
- WriteFreely `500a04e1100c3bd456f6f3b12cc90cca36436c76` checks blog quota in the datastore. Its local-collection creation comparison remains open; reading this patch is not implementation credit.

## Native changes

Websocket topic access, blocks, mutes and optional thread containment do not
replace status audience permission. The final streaming renderer now loads
the object and applies the existing Visibility policy before serializing an
update or edit. Both the envelope and loaded object must permit the viewer;
an open group/source topic or a public Announce cannot expose a private object.
Anonymous renders also respect activity-access restrictions. Fresh policy
checks apply after subscription, including an unfollow.

HashtagFollow already serializes creation with a user-row lock, checks
idempotent follows before the cap and coordinates insertion with tag cleanup.
No new quota or redundant locking is added. The missing 422 API response is
documented, with route regressions for capacity, repeated follow/unfollow and
slot recovery.

## Evidence boundaries

New tests exercise real stored posts, audiences, route validation and the
authenticated transport render callback. They do not prove a network
websocket handshake, native peer wire delivery, multi-node HA behavior or
the complete release. Existing stream and hashtag cleanup regressions are
included in focused qualification. No frontend runtime code changes here.

The consolidated security/dependency/vendor, matrix, deployment and browser
soak gates remain required.

The final unchanged-original run fails 15 of 27 new cases without harness
errors. Synthetic Announce wrapper denial already passed in the original;
those checks are retained protection, not new defect credit. The excluded
conversation deletion case initially exceeded its 100 ms mailbox deadline.
It now waits for bounded streamer completion and checks delete/conversation
payload identities independently of parallel delivery order, with the erratic
exclusion removed. Focused proof remains distinct from release qualification.
