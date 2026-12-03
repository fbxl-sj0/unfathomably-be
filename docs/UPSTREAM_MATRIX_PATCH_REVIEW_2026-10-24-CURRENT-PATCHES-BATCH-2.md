# Upstream matrix patch review: current patches, batch 2

Date: 2026-10-24

This note records implementation-level dispositions from the current matrix
review. A disposition here is not a claim that the corresponding CSV row has
been formally closed.

## PieFed

Reviewed PieFed PR #1925, “Adapt to changes in RSS feed creation wrt language,
gallery” (merged 2026-10-16):

- The PR removes a hard-coded channel language and a custom per-entry language
  extension while retaining Dublin Core language metadata.
- It ensures a gallery's representative image receives `media:content`
  metadata even when the gallery representation is not an empty list.
- Unfathomably's RSS item template iterates every ActivityPub attachment.
  `FeedView.media_content_xml/2` emits each attachment's URL, MIME type,
  positive file size, and optional description. Nonsensitive attachment
  previews are also included in encoded item content. The gallery media
  behavior is therefore already covered; no duplicate code change is needed.
- The inspected Unfathomably item template does not emit per-item Dublin Core
  language. Confirm the stored ActivityPub language representation before
  deciding whether to add it. The reviewed code does not set the channel to an
  incorrect hard-coded English value.

## PieFed RSS language implementation (2026-10-27)

- ActivityPub object validation retains language as a scalar checked by
  LanguageCode; the feed view passes stored object data to both RSS item
  templates. Both user and tag RSS renderers now emit escaped
  dc:language only for valid values, and both roots declare the Dublin
  Core namespace. Missing and malformed values are omitted.
- Added controller regressions for valid, absent, and hostile invalid
  language values in both user and tag RSS feeds. Elixir/EEx syntax checks
  and a byte-pinned patch applicability check passed. BE ExUnit was not run
  on this Windows host because the majic dependency requires
  arpa/inet.h; CT136 was not invoked.
- The retained review identifies PieFed PR #1925 but does not preserve the
  exact language-change commit SHA. Existing notes describe b33087e0... and
  b457e6c4... as RSS media-serialization commits, so neither is claimed
  here as the language patch identity.

## BookWyrm

Reviewed BookWyrm PR #4225, “search in list”:

- BookWyrm applies a query to the full list queryset before pagination and
  searches title, author, ISBN, OCLC, ASIN, and related edition metadata.
- Unfathomably FE already searches saved Worlds entries by title, author, and
  returned presentation metadata, with regression coverage for ISBN and format.
- The FE previously requested at most 200 state rows and filtered locally. The
  BE now applies each bounded query term to saved presentation metadata and
  object URIs before applying that response limit; the FE debounces the query
  and keys cached results by it. At this review's capture time, pagination
  beyond 200 matching results remained separate work.

### BookWyrm local follow-up - 2026-10-27

The saved-world endpoint now returns bounded keyset pages and the FE exposes a
Load more control for subsequent matching entries. The BE retains the same
family, query, state, and public-visibility filters across pages. FE behavior
coverage passes 6/6; FE TypeScript and targeted ESLint checks pass; BE formatting
passes. BE ExUnit was not run on this Windows host because the native `majic`
dependency requires `arpa/inet.h`. The exact upstream commit SHA for PR #4225 is
not retained in the source records, and this local follow-up does not establish
membership in the unreconciled Audit A206 cohort.

## Misskey

Reviewed commit `e60942b3f2e3`, which normalizes URLs before prohibited-word
checks. The BE keyword policy already applies Unicode normalization and case
folding, decodes URL components safely, and checks an IDNA-decoded hostname
variant. This behavior is already present; do not duplicate it.

## Mastodon

Reviewed commit `a9a92ba433b2`, introducing modular persistent server checks
for version, media privacy, migrations, job processing, rules, and search
indexes. Unfathomably already has overlapping database, queue, and search
health reporting. A media-privacy probe would need to validate the actual
external media-serving configuration rather than infer safety from the BE
process, so it is not a safe drop-in port from the inspected evidence.

## NeoDB

Reviewed commits `3cee2101a0cb` and `cb877ba099f6` covering image EXIF
orientation, multi-picture JPEG handling, and preserving dimensions when an
EXIF rewrite fails. Unfathomably's image metadata path keeps dimensions
independent from optional blurhash generation, so blurhash failure does not
discard valid dimensions. The upload pipeline does not use NeoDB's same EXIF
rewrite sequence; no duplicate rewrite was introduced.

## Other scanned projects

- PeerTube's newest scanned commit was translation-only.
- Diaspora's latest scanned code changes concerned autoloading and development
  container setup, with no direct federation behavior to port identified.
- NodeBB's recent dependency updates target libraries outside the BE runtime.
  Reviewed the separate federated-topic search fix at commit
  `1169aff595f36bdd7337067c16fae28681b7c148` (#15043). It widens NodeBB's
  `in:topic-<tid>` parser from numeric IDs to non-whitespace IDs so UUID-backed
  remote topics can be searched. Unfathomably has no `in:topic-*` query
  operator; the status search controller passes the query to the existing
  full-text backend. There is no matching numeric-ID assumption to fix, so no
  runtime patch is selected. Adding in-thread search would be a separate FE/BE
  feature and must resolve opaque IDs while enforcing the normal thread and
  status visibility rules.

The Books search change updates BE and FE runtime behavior. The PieFed
per-item language gap is implemented as described above; ExUnit remains
unrun. The NodeBB follow-up is now resolved against its exact patch SHA; the
branch-head commit was not used as a substitute.
