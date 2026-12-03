# WordPress ActivityPub current-head review (2026-10-20)

## Current upstream head

The official GitHub commits API reported `aa65a64a683a4b97899fdf110d9d92d7ab16f099` as the latest commit on `Automattic/wordpress-activitypub`, dated 2026-10-19. The reviewed window also includes its immediately preceding summary-generation commit, `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1`.

## Patch dispositions

- `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b` makes the WordPress-generated summary stable on the post permalink, respects the `<!--more-->` cut, and keeps Details block titles. Its generated teaser semantics are WordPress-specific. Unfathomably exposes ActivityPub `summary` as Mastodon `spoiler_text`; deriving a teaser from `content` or changing that mapping would conflate previews with content warnings. No port selected.
- `aa65a64a683a4b97899fdf110d9d92d7ab16f099` skips malformed remote attachments, classifies non-image media separately, validates absolute HTTP(S) URLs, caps candidates, and appends only image attachments to image content. The local `ArticleNotePageValidator` already drops malformed optional media, filters and bounds candidate records, preserves bounded overflow links, and delegates URL representation normalization and HTTP(S) validation to `AttachmentValidator`. No duplicate port selected.

## Local evidence and disposition

The relevant local paths are `lib/pleroma/web/activity_pub/object_validators/article_note_page_validator.ex` and `lib/pleroma/web/activity_pub/object_validators/attachment_validator.ex`, with malformed-attachment and overflow coverage in `test/pleroma/web/activity_pub/object_validators/article_note_page_validator_test.exs`. Existing handling is intentionally broader than WordPress's image-append behavior because the local API preserves video, audio, document, and overflow-link attachments.

Both commits received patch-level review. No runtime source change or qualification run was needed for this disposition.
