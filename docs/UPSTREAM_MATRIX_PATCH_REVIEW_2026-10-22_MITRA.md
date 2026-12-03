# Mitra matrix review: FEP-8967 link rendering

Reviewed 2026-10-22.

## Upstream commits

- Current Mitra `main`: `94f86de087ed287cdca364af8e24fadcd8010dc5`, a documentation-only federation guide update.
- Relevant implementation commit: `cd3ea75324d5afb72bd35772eb90840ad0fd445c`, "Don't append FEP-8967 links to post content".

The implementation avoids appending an attached link URL to a Note's content
when that URL, including its escaped form, is already present in the content.
This prevents duplicate link text in Mitra's own rendering path.

## Unfathomably disposition

No code change is indicated by this commit. Unfathomably does not append an
ActivityPub Link attachment URL to the object's content. Its existing path
extracts a safe URL from a Link attachment before falling back to HTML content
links (`Pleroma.HTML.extract_first_external_url_from_object/1`), then uses
that URL for rich-media card lookup. Link-only attachments remain eligible for
card generation; non-Link attachments continue to suppress link-preview
backfill. The API status view renders the resulting card separately from the
post body.

Relevant local files:

- `lib/pleroma/html.ex`
- `lib/pleroma/web/rich_media/card.ex`
- `lib/pleroma/web/mastodon_api/views/status_view.ex`

The Mitra change is therefore a producer-side duplicate-content guard, not a
missing interoperability behavior in Unfathomably. Runtime presentation of a
particular remote link still depends on the remote object shape and successful
rich-media metadata retrieval; this source review does not claim live
verification.

## Sources

- Mitra implementation patch: <https://codeberg.org/silverpill/mitra/commit/cd3ea75324d5afb72bd35772eb90840ad0fd445c.patch>
- FEP-8967: <https://helge.codeberg.page/fep/fep/8967/>
