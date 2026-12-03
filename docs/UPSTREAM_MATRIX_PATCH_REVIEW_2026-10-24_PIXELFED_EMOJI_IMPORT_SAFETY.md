# Pixelfed remote custom-emoji import safety - 2026-10-24

## Upstream change

Repository: [Pixelfed](https://github.com/pixelfed/pixelfed)
Commit: [`6fb6496`](https://github.com/pixelfed/pixelfed/commit/6fb6496)

The importer now requires the fetched ActivityPub document's declared `id`
host to match the host of the URL it fetched before using `(shortcode, host)`
as the cache collision key. This prevents one host from claiming another
host's emoji identity. It also leaves the old image in place until the new
media is fetched, stored, and its path saved, so a failed reimport does not
break an otherwise working emoji.

## Local audit questions

This review does not establish whether Unfathomably has the same import path
or whether its current source already enforces an equivalent identity check.
Before porting, trace each remote emoji ingestion path and establish:

- which validated fetch URL is authoritative for the remote emoji identity;
- whether the document ID host is checked against that fetched host before
  creating or updating a `(shortcode, domain)` entry;
- whether failed or malformed replacement media can delete or orphan the
  previous working file;
- whether redirects and alternate ActivityPub IDs preserve the existing SSRF,
  origin, and cache-key protections.

Do not compare raw URLs byte-for-byte: the upstream fix intentionally compares
the declared ID host, because valid actor/object paths can differ. Do not copy
host-only equality as a general same-origin check; scheme and effective port
remain relevant wherever the local security contract is origin-based.

## Disposition

Potentially transferable security and availability improvement. Local parity
and a corresponding regression case remain unverified, so no source change or
vulnerability claim is made. The next source pass should cover hostile
cross-host identity claims, differently cased host names, failed replacement
fetches, and successful replacement cleanup while preserving existing SSRF
and media ownership guards.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_PIXELFED_EMOJI_IMPORT_SAFETY.md -->
