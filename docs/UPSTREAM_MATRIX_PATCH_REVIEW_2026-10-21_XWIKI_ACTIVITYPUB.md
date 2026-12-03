# XWiki ActivityPub current-head review

## Upstream snapshot

- Repository: `xwiki-contrib/application-activitypub`
- Branch: `master`
- Head: `808ff9cc4af29b4e298eee8ee152da7c373e66f5` (release preparation)
- Last behavioral commits reviewed: `7ec4ee9b5e9de177795c010b9b696553fd968bbc`,
  `e1d2ae3ad7417feaa2650069e04c8d4b9f48ce99`, and
  `5e77b2adf6a5a69562a5c541a6dabc374fc0ccfc`.
- Development harness commit: `e82294a08f42c4498be13620a25e0f2f99d8124b`.

## Patch dispositions

- `XAP-115` disables Jackson's timestamp serialization for outgoing ActivityPub
  date fields while retaining support for previously stored numeric dates.
  This is a Jackson-specific fix. The BE's ActivityStreams serializer already
  emits ISO-8601 date strings, and its date compatibility path accepts legacy
  numeric timestamps. No port identified.
- `XAP-114` uses the actor-advertised public-key ID for outbound HTTP
  signatures, with `actor#main-key` as its fallback. Local Pleroma-compatible
  actors advertise that same `#main-key` identifier; the existing key
  resolution work handles remote actors that use separate key documents. No
  port identified.
- `XAP-113` changes XWiki's Solr initializer to use its base class schema
  accessor instead of a client field that is always null. This BE uses
  Ecto/PostgreSQL rather than a Solr core initializer, so the lifecycle issue
  does not map to a local subsystem.
- `e82294a` adds a Docker-based XWiki/Mastodon developer environment. Its smoke
  script explicitly checks basic plumbing and leaves full federation flows to
  manual UI testing. The canonical BE already contains
  `build_scripts/unfathomably-xwiki-smoke.sh`; no duplicate harness was added.

The older note about graceful shutdown during extension indexing did not match
the current official repository history retrieved for this review. It is not
being used as evidence for or against the commits above.

## Sources

- [XAP-115 date serialization](https://github.com/xwiki-contrib/application-activitypub/commit/7ec4ee9b5e9de177795c010b9b696553fd968bbc)
- [XAP-114 signature key ID](https://github.com/xwiki-contrib/application-activitypub/commit/e1d2ae3ad7417feaa2650069e04c8d4b9f48ce99)
- [XAP-113 Solr initializer](https://github.com/xwiki-contrib/application-activitypub/commit/5e77b2adf6a5a69562a5c541a6dabc374fc0ccfc)
- [XWiki/Mastodon developer harness](https://github.com/xwiki-contrib/application-activitypub/commit/e82294a08f42c4498be13620a25e0f2f99d8124b)
