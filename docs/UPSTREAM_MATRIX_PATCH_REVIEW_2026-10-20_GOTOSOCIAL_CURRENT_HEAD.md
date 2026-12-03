# GoToSocial current-head review

Source: [GoToSocial commit d02dc1533a89aa71aed9235ececfc6676795693f](https://codeberg.org/superseriousbusiness/gotosocial/commit/d02dc1533a89aa71aed9235ececfc6676795693f)

The official Codeberg API identifies this as the `main` head, committed
2026-10-19. It catches JSON parsing errors in the admin ActivityPub-URL debug
view (`web/source/settings/views/admin/debug/apurl/index.tsx`). The FE/admin
has no equivalent debug screen, so there is no direct behavior to port.

The related search overhaul,
[`49d891062d746a17654f364b3b914b72bd393104`](https://codeberg.org/superseriousbusiness/gotosocial/commit/49d891062d746a17654f364b3b914b72bd393104),
is a valid official Codeberg commit from 2026-10-14, not an unmapped GitHub
SHA. A focused search-surface comparison is now recorded, but this is not a
complete patch review and does not close the GoToSocial lane. Local
`Pleroma.Search` already parses status operators for reply/sensitivity/origin,
media and poll presence, author, and follower relationships. The PostgreSQL
backend searches both status content and warning summaries; optional
Meilisearch is a separate backend with a PostgreSQL fallback for filters it
cannot represent. Therefore the upstream SQLite FTS5 and new PostgreSQL index
architecture are not portable as a wholesale patch.

The concrete status-query gaps exposed by this comparison are `before:` and
`after:` date filters plus field-specific `content:` and
`content_warning:` searches. They need separate semantics, performance, and
test review before implementation. GoToSocial's `username:`, `domain:`, and
`note:` account operators have not yet been compared with Unfathomably's
account-search path. Treat these as open candidates, not confirmed defects.
