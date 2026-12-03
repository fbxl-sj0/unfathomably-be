# ActivityPub deletion visibility

Unfathomably acknowledges a known deleted object with HTTP `410 Gone` and a
Tombstone only when the requester can see its original audience. A requester
outside that audience receives `404 Not Found`, as for the original post.

Deletion retains the actor, `to`, `cc`, direct-message flag and list-message
identifier internally. Content, attachments and blind-recipient fields are
erased. These retained access fields are not included in the wire Tombstone,
which contains only the JSON-LD context, ID, type, former type and deletion
timestamp. Normal timeline visibility still rejects every Tombstone.

Public and unlisted deletions remain dereferenceable unless instance anonymous
activity restrictions apply. Direct and followers-only deletions use the same
recipient/follow rules as their original posts. Local-only deletions remain
unavailable to remote actors and anonymous visitors. Authenticated responses
retain the existing private, no-store cache policy. HEAD uses the same access
decision as GET, with no response body.

Old Tombstones may have lost their audience when they were created. Missing
addressing metadata is not proof that a post was public. Those records fail
closed; this repair does not guess their original visibility or reconstruct
deleted content. No new retention period or automatic hydration is introduced.

The ordinary object-fetch boundary follows the authorization-before-Tombstone
lesson from [Fedify's object dispatcher change](https://github.com/fedify-dev/fedify/commit/159ea47161e400f818718ce7566960277e5379b6).
Portable object proof and gateway behavior are separate contracts and are not
changed by this repair.

<!-- end of deleted-object-visibility.md -->
