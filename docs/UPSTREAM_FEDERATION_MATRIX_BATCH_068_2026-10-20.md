# Federation matrix patch review: batch 68

Date: 2026-10-20

## Recent cross-project dispositions

- `LemmyNet/lemmy@75c14a94fe4aaad58d534491ab488b983b49f48b` prevents shared
  caching of authenticated front, notification, and moderation RSS feeds.
  Local RSS/Atom routes have no authenticated front, notification, or
  moderation feed. User feeds are anonymous and contain only public or
  unlisted activities; tag feeds contain public activities. No cache-policy
  port is indicated for these routes.
- `Automattic/wordpress-activitypub@dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1`
  adjusts WordPress's outbound excerpt generation around its `<!--more-->`
  marker and Details blocks. The ActivityPub object already carries separate
  `content` and `summary`; no matching inbound transformation is required.
- `Automattic/wordpress-activitypub@aa65a64a683a4b97899fdf110d9d92d7ab16f099`
  accepts a bare-string attachment URL. The BE's attachment validator handles
  URL strings inside attachment objects, not a bare string used as the whole
  attachment value. The latter now becomes a generic `Document` with a
  validated HTTP(S) URL. MIME inference and image/video/audio preview behavior
  remain open; this is partial compatibility, not full parity.
- `superseriousbusiness/gotosocial@49d891062d746a17654f364b3b914b72bd393104`
  is a broad search rewrite, including SQLite/PostgreSQL full-text indexing and
  many query operators. The recorded search candidate is now fully
  dispositioned against the supported PostgreSQL deployment: the BE already
  has GIN/RUM-backed PostgreSQL full-text queries, optional Meilisearch,
  structured status operators including `is:local`, `is:remote`, media/poll,
  reply, author, and relationship filters, and account search constrained to
  followed users. GoToSocial's SQLite FTS path does not apply to this
  PostgreSQL-only backend. No additional search port is indicated by this
  commit's search behavior.

The 16-commit recent slice now has 15 closed dispositions, 1 partial
implementation candidate, and no remaining local-evidence checks. The
remaining partial candidate is WordPress bare-string media preview parity.
Tests and deployment were not run in this batch.

## Whole-matrix accounting remains separate

- Behavior matrix: 52 lanes, 51 source-backed repositories, and one
  behavior-only lane.
- Current-head discovery: 50 concrete source results are recorded; the
  microblog.pub SourceHut source/head crosswalk remains unresolved.
- Historical ledger: 1,412 rows across 33 streams; unique-SHA dispositions
  are not reconciled, so there is no honest aggregate commit completion count.
- Separate API/UI ledger: 206 entries are open or need revalidation. They are
  not confirmed defects and overlap the commit queues.
- The dated Mastodon seven-day screen remains 14 of 103 dispositioned and 89
  open; this batch does not change that denominator.

## Next work

1. Review the uninspected current-head windows across the remaining source
   repositories, joining each result to a stable repository and full SHA.
2. Continue the WordPress media-preview candidate only after its attachment
   behavior is covered end to end.
3. Reconcile the 1,412 historical rows by SHA before publishing an overall
   remaining-commit count.
4. Resolve the microblog.pub SourceHut mapping through authoritative source
   metadata; do not substitute the stale GitHub mirror head.
### WordPress attachment preview parity follow-up (2026-10-20)
- The prior 15/16-closed, 1-partial status is superseded: the final candidate is
  covered by the existing FE attachment normalizer. For an unknown attachment
  type with generic MIME, it infers a supported media type from the safe URL
  extension rather than guessing from MIME alone.
- Focused verification: FE attachment normalizer and schema suites, 2 files and
  17 tests passed.
- Disposition: closed as already covered; no redundant MIME inference or source
  change added. This makes batch 068 16/16 dispositioned.
