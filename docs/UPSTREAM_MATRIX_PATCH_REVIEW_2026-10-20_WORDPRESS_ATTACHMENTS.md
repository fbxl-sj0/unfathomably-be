# WordPress ActivityPub attachment patch review (2026-10-20)

## Upstream change

Reviewed Automattic/wordpress-activitypub commit
`aa65a64a683a4b97899fdf110d9d92d7ab16f099`. The patch normalizes single and
multiple attachment forms, limits inspected candidates, filters malformed or
unsupported URLs, separates media types, and only appends image attachments to
image content.

## Local comparison

The corresponding local path is `ArticleNotePageValidator` followed by
`AttachmentValidator`. The ActivityPub validator treats attachments as
optional metadata: malformed candidates are discarded without rejecting the
whole post, accepted candidates are bounded, URL forms are normalized and
restricted to absolute HTTP(S), and media metadata remains available to the
existing API and frontend renderers. It also preserves useful non-image media
and overflow links, which is broader than WordPress's image-content handling.

## Disposition

No source change is needed. Copying WordPress's image-only presentation rule
would discard video, audio, document, and link behavior already supported by
Unfathomably. The existing local validator is the appropriate compatibility
boundary, and the reviewed patch does not establish a missing behavior.

## Scope and qualification

This is a patch-level no-port disposition for the attachment commit only. It
does not close the WordPress behavior lane or qualify unrelated source changes.
No product tests, build, or deployment were needed or run for this no-change
review.
