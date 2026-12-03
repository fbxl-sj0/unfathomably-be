# Native optional hashtag metadata integrity

The Pixelfed name-identity comparison in checkpoint native-api-ui-138 led to a
follow-up of the earlier native object-parsing boundary. Batch hashtag creation
already ignores non-text names, but object extraction previously called
`String.downcase/1` before those entries reached the batch helper. An incoming
`Hashtag` with a null, numeric, boolean, list or object name could therefore
reject an otherwise valid post.

Object extraction now accepts only binary names and legacy binary text tags.
Malformed optional entries are ignored while valid tags, post content and the
original wire metadata are retained. Existing prefix, lowercase and duplicate
handling for valid names are unchanged. This is not a relaxation of object
actor, signature or visibility validation.

The focused suite contains twelve cases covering extraction, changesets,
embedded rendering and database persistence. Its result is recorded separately
in the checkpoint proof; this document does not claim a test has passed merely
because it has been written.

The create/association-versus-pruning race remains a separate unresolved
comparison. This parser repair does not prove row-lock atomicity, signed peer
delivery, full release qualification, HA deployment or browser behavior.

<!-- end of UPSTREAM_MATRIX_NATIVE_OPTIONAL_TAGS_2026-10-06.md -->
