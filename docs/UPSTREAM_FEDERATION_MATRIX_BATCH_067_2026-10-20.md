# Federation matrix patch review: batch 67

Date: 2026-10-20

## Reviewed commits

- `flohmarkt/flohmarkt@87ac2c47de3eb2152b48bad1cb87e8b259c3d446` keeps the
  `tag-cloud` element in the item page when the initial tag list is empty. The
  upstream page script requires that element when a user adds the first tag.
  Unfathomably's marketplace surface is a typed discovery and listing workflow;
  it does not use Flohmarkt's page script or mutate that DOM element. No local
  equivalent defect was found.
- `activitypods/activitypods@447325b127c7325b0be1d0a9dbc2783ca0c436e9` compresses
  profile pictures to JPEG before upload. The FE profile editor already routes
  avatars through the shared image-resize hook with a 400-by-400 pixel bound and
  200 KiB target; re-encoding every format as JPEG would be redundant and could
  discard transparency or animation.
- `friendica/friendica@ec809e9222fd0420b99a86e0f90a6285efa48de1` contains a
  15-commit integration-test series for Mastodon-compatible API routes,
  authentication, throttling, status operations, and media deletion. It adds no
  runtime behavior. Unfathomably's API and live federation smoke coverage are
  the closer boundary; no specific missing test was established from this
  series.
- `framasoft/mobilizon@f2590486f6ee056f01fa05412a16f9a08c65357e` only prepares
  release version 5.2.5-RC1 and updates corresponding snapshots.
- `discourse/discourse@3f2bf92368c78a7fa9a755f3d046adf35dd4459b` fixes chart
  colors when CSS custom properties contain `light-dark()` or nested `var()`.
  The same browser boundary existed in the FE favicon badge renderer, which
  passed the raw `--badge-notification` token to canvas `fillStyle`. The FE now
  resolves the inherited theme token through a temporary CSS color property
  before drawing and has focused coverage for configured, missing, and invalid
  tokens.

## Source-head accounting

The existing 52-lane current-head snapshot had one unresolved repository. The
official Codeberg API now resolves it to `flohmarkt/flohmarkt`, whose current
head is the commit reviewed above. This closes source-head discovery at 52 of
52 lanes; it does not mean every historical or current commit has been
patch-reviewed. Patch-review progress remains tracked by repository and SHA,
not by the number of notes.

## Remaining review boundaries

- Correction (2026-10-20): Iceshrimp commit
  `feee759dc4e8b54c96917a82da654589f490c5cb` is the current head of the
  separate `iceshrimp/iceshrimp` JavaScript repository, not
  `iceshrimp/Iceshrimp.NET`. The latter remains covered by its own reviewed
  source lane. The JS commit was retrieved through the correct repository's
  Git transport and patch-reviewed; see
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_ICESHRIMP_JS.md` for the complete
  disposition. Do not infer repository identity from the shared project name.
- GoToSocial debug-response commit `d02dc1533a89aa71aed9235ececfc6676795693f`
  is already patch-reviewed in Batch36. It fixes malformed JSON handling in an
  admin diagnostic view and has no direct local counterpart; it is not an open
  review item.
- No BE runtime change or production deployment is part of this batch.

## Supplemental dispositions

- Owncast source reconciliation is closed against the [official release history](https://github.com/owncast/owncast/releases): the matrix target is `owncast/owncast:0.3.0`, currently listed as latest; `v0.2.5` is a real prior release, while `0.25` is not a release tag and does not identify a second source copy. The canonical BE and active Pleroma worktree smoke scripts are byte-identical (SHA-256 `CE1029A430EF46C6223C3F96ADDCC1DFB4C349CFD0B6E0DABA9EF18C45B29C1C`), as are their workflow-browser scripts (SHA-256 `779EC1372F02A72633DF078915356F91E9E2430330714D72B49677AE7B9FADCF`); both smoke scripts pin v0.3.0. No source-copy merge or runtime change is required.
- Castling.club head `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` is dependency maintenance. Its one-week npm release-age gate has an existing native equivalent in canonical FE: Yarn 4.18.1 with `npmMinimalAgeGate: "1w"`. No duplicate config change is needed.
- Source-head discovery is 52/52 matrix repositories. This is not a claim that all current heads or commits have received patch-level review.
- FE favicon canvas-color fix remains qualified: focused Vitest 3/3 passed; focused ESLint passed with zero warnings. No BE runtime change or live deployment in this batch.

## Matrix patch follow-up and accounting correction

- WriteFreely commit `5d1bc057e86aafb6888bf301376b46ea5e0620e7` is the merge of the IPv6 transition-address federation-guard fix (second parent `b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89`). The local BE already rejects IPv4-compatible, 6to4, Teredo, mapped/translated, and private NAT64 destinations; public-only connections pin validated addresses, and native Hackney redirects are disabled so each redirect is checked. Added a socket-level 6to4 redirect rejection case to the existing Gun/Hackney/Finch matrix and recorded it in CHANGELOG.md.
- `mix format --check-formatted test/pleroma/http/public_redirect_wire_test.exs` passed. The focused test did not reach ExUnit: the Windows make environment split this checkout's space-containing path while compiling `:gun`; no test assertions ran, so the new wire case remains unqualified.
- WordPress ActivityPub `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b` builds a Gutenberg-aware summary from filtered content and the Read More boundary. Its behavior is WordPress rendering-specific and does not justify changing local ActivityPub summary/content-warning semantics.
- BookWyrm `67adbe9d5a98` records last-editor attribution in book/series editing forms. It does not alter ActivityPub federation behavior and has no direct local catalogue edit path to port.
- Correction: the earlier supplemental sentence saying source-head discovery was 52/52 was wrong. Fifty-two is the mapped-repository/behavior-lane denominator, not a verified latest-head refresh count. The October 1 commit-window CSV contains 1,412 rows across 33 project/repository/branch combinations and is not the full matrix census. The October 19 supplement's 25/52 refresh figure is not yet reconciled against overlapping refresh records, so no unique current-head numerator is verified. This correction supersedes the earlier 52/52 statement.
- No BE runtime source or live node changed in this follow-up.

## Search and repository-denominator follow-up

- The official source-note census contains 53 rows: 52 mapped source repositories plus the rejected FediGroups attribution. This confirms the repository denominator only; it does not establish how many current heads have been refreshed.
- The GoToSocial Oct. 14 full-text-search commit was already counted as reviewed in the Oct. 18 checkpoint; this is a deeper local-equivalence check, not a new commit review. Canonical BE currently parses eight status filters (`is:reply`, `is:notreply`, sensitive pair, media pair, poll pair). The upstream commit additionally offers author/date/content/content-warning/locality/relation predicates and account-field qualifiers. The existing SQL and Meilisearch paths would need parity before adding syntax; the separate SQLite/PostgreSQL tokenizer architecture is not a direct transplant.
- Iceshrimp's `feee759dc4e8b54c96917a82da654589f490c5cb` patch endpoint returned the Forgejo sign-in page rather than a diff. It remains unreviewed at patch level; no conclusion is drawn from its subject.
- No additional code change or commit count is claimed from this comparison. The precise current-head numerator remains unreconciled.
