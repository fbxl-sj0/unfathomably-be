# WordPress ActivityPub patch review: attachments and summaries

## Attachment normalization

Commit `aa65a64a683a4b97899fdf110d9d92d7ab16f099` adds bounded extraction,
single-value normalization, media-type classification, and rejection of
unusable URLs before WordPress renders remote attachments.

Canonical BE source already normalizes singleton attachment maps and URL
strings alongside lists in `Transmogrifier.fix_attachments/1`, bounds remote
attachment candidates before per-item mapping, validates HTTP(S) URLs, and
normalizes declared media types. Existing regression cases cover singleton
maps, video MIME types, and malformed entries. WordPress's separate behavior of
inserting image attachments as Gutenberg content blocks does not map to our
typed attachment rendering. Disposition: already covered; no code change
selected. Existing tests were not run in this review.

## Summary and more-marker handling

Commit `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1` builds a federated summary
from filtered Gutenberg content, preserves Details-block titles, and honors
WordPress's `<!--more-->` marker even when generating the post's own ActivityPub
representation.

Our ActivityPub path carries the object's `content` and `summary`; it does not
generate a CMS excerpt from block-rendered HTML. The status `summary` is exposed
as a content warning, not as a generated preview excerpt. There is no equivalent
local workflow to which the WordPress block/excerpt filters can be ported.
Disposition: not applicable; no code change selected.

## Source references

- [Attachment extraction commit](https://github.com/Automattic/wordpress-activitypub/commit/aa65a64a683a4b97899fdf110d9d92d7ab16f099)
- [Filtered summary commit](https://github.com/Automattic/wordpress-activitypub/commit/dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1)
