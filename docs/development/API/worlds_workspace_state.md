# Personal Worlds workspace state

The `/api/v1/discovery/native-objects/state` endpoint stores one authenticated
user's reading, watching, progress or other workflow state for an object URI.
It does not edit that object's author-controlled ActivityPub document, create a
status, or publish an activity. New entries are private by default.

- `GET` requires `read:statuses`; `PUT` and `DELETE` require `write:statuses`.
- `PUT` requires `object_uri`. New entries also require `family` and `state`.
- Omitted fields retain their stored values. Explicit `false` and zero are not
  omissions. Null clears nullable progress, rating and note fields.
- `family`, `state`, `public` and the `presentation` container cannot be null.
  Invalid changes return `422` without partially updating the entry.
- Object URIs, notes and cached text must be valid UTF-8 without NUL characters.
  Invalid object URIs are rejected before database lookup as well as on writes.
- `presentation` is a flat, bounded display cache. A partial map preserves
  omitted fields, `{}` leaves it unchanged, and a null value removes that
  selected cached field. Supported keys are `title`, `subtitle`, `author`,
  `image`, `media_url`, `source_host` and `duration`.
- `expected_updated_at`, when supplied, must match the current workspace
  revision. A stale revision returns `409` without changing the entry.
- Public profile listings and participation counts include only entries whose
  `public` value is true. Turning it off does not publish another post.

For example, this existing-entry update resets progress and removes a cached
cover while preserving the other saved metadata:

```json
{
  "object_uri": "https://books.example/editions/123",
  "progress": 0,
  "public": false,
  "presentation": {"image": null}
}
```

These partial-update rules are specific to personal workspace state. They are
not generic deep-merge rules for native-object authoring or incoming signed
ActivityPub updates.
