# Upstream matrix patch review: 2026-10-20 current-head batch 2

This receipt records exact current-head work screened in this batch. A lane
head refresh is not a full history audit, and a no-port applies only to the
patches named here.

## Reviewed and dispositioned

- BookWyrm `158bfdb9cc7222475631ca25c72616fbde3f6961` merges the post-delete
  redirect repair from `7087253552116a2588020becd5b3bc1fb3ad2161`. It exposed
  a local FE issue: deleting a post from its detail route returned to the
  deleted detail URL on success. Canonical FE now stays on the author profile
  after success and returns to the detail only when deletion fails. A focused
  regression case covers both paths.
- BookWyrm `4057` filters inactive accounts from follower/following pages.
  Canonical BE already builds both `get_followers_query/1` and
  `get_friends_query/1` with `is_active: true`; no BE change is needed.
- Wanderer `298d3369354862d96bd1f769880a047ca90e2b2e` removes the
  PocketBase month comparison that excluded notifications during part of the
  year. FE notifications use cursor-based API pagination and have no month
  cutoff; no equivalent defect was found.
- Manyfold `7a5411e5aa209aa5af19017f48a43edc7bfd5d8c` is a test/CI fix. No
  user-visible behavior changes in that exact merge were applicable.

## Workload accounting

- The matrix has 52 behavior lanes: 51 source-backed and one behavior-only.
- The last reconciled inventory recorded 50 concrete source heads and one
  unresolved SourceHut microblog.pub head. The current-head review numerator
  is still not SHA-joined to all 52 lanes, so the 50 count is not a completed
  review count and the remaining number of patch reviews cannot be reduced by
  simple subtraction.
- This batch screened three project heads (BookWyrm, Wanderer, and Manyfold),
  dispositioned the named behavior patches, and found one FE defect. The FE
  workflow test passed all 31 cases, and ESLint passed with zero warnings for
  both changed files.
- Separate overlapping queues remain: 1,412 historical repository/SHA rows
  with dispositions but no complete patch-receipt join; Mastodon 2026 receipts
  conflicting at 7/103 versus 14/103; Mastodon 2025 last recorded at 113/119
  open; 206 stale API/UI candidates; and two previously implemented changes
  still requiring qualification. These are not additive backlog counts.

The next batch should reconcile exact per-lane head SHAs and continue the next
behavior-bearing commits, rather than repeat closed platform checks.

## Current-tip refresh addendum (2026-10-20)

Twelve official branch tips were refreshed in this continuation. Five produced new exact patch dispositions; seven matched already-reviewed heads.

New exact dispositions:
- Funkwhale `09016b286c5ef876d1615b403783d4a8f7afa963`: only `front/src/locales/fa_IR.json` changed; translation-only.
- Friendica `ec809e9222fd0420b99a86e0f90a6285efa48de1`: the merge adds integration tests and PHPStan suppressions but no runtime application change.
- Pixelfed `ee3efedbef65852f6eec0f3447f51af6f7c9893a` / PR #7853: normalizes legacy `App\Profile` user-filter rows and removes duplicate IDs in 1,000-row chunks. This is Pixelfed schema cleanup; no equivalent local migration was identified.
- WordPress ActivityPub `64be4face5610b4535f4eb38fe0536779af85182`: excludes replies to remote posts from WordPress comments feeds/widgets. This is a WordPress reader-comments surface, not a local ActivityPub delivery or post-feed behavior; no source change selected.
- NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b`: adds source-separated recommendation results and a paginated dismissed-recommendation endpoint. The FE already has per-user NeoDB activity dismissal state, but the local Books workflow has no recommendation feed to consume this API; no parallel unused endpoint was added. Treat source-separated catalogue recommendations as a future product candidate, not a closed implementation.

Revalidated against prior exact receipts: PeerTube `1e499b13d1ef16d1be2b2707b3e09f750764c43f` (translation-only), Misskey `8802b29c1336a29c39dfcdd98a1045b9bdef36e6` (inbound WebSocket frame cap already implemented), BookWyrm `158bfdb9cc7222475631ca25c72616fbde3f6961` (delete-route repair already implemented), Mobilizon `f2590486f6ee056f01fa05412a16f9a08c65357e` (release preparation), Hubzilla `95a57660bf2a51077140b067067ac32973dee9c9` (version metadata), Vervis `08ce4d8018a88d85618cde70a524dc5a2b3bb567` (UI-only), and WAFRN `0e1d009ac19ffc6a3d81560d7c8567eeb1f86847` (CSS-only).

GoToSocial `49d891062d746a17654f364b3b914b72bd393104` was re-opened for its concrete search behavior. The patch combines SQLite/PostgreSQL-specific FTS/index changes with `before:`, `after:`, `content:`, and `content_warning:` operators. The large FTS redesign is not a safe direct port. The smaller filters remain a partial disposition: date semantics must use published time rather than ingestion time, and field-specific text filters need matching indexes/query-plan evidence before implementation on the large local database.

This is 12 refreshed tips, five new full patch dispositions, and seven current tips confirmed against existing receipts. It is not a matrix-wide patch-review numerator. No product source changed, and no build, test, lint, synchronization, or deployment ran in this continuation.
