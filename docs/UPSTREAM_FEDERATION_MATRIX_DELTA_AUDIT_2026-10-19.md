# Upstream Federation Matrix Delta Audit - 2026-10-19

## Scope and accounting

The 2026-10-18 reconciliation remains authoritative: 52 behavior lanes and
52 mapped source repositories. The raw census has 53 rows because it retains
one rejected FediGroups attribution candidate. FediGroups is a hosted,
behavior-only lane; no source-backed commit history is assigned to it. This is
a partial head refresh, not a complete refresh or patch-level review. The 18-head,
24-head, and 25-to-41-head figures in adjacent October 19 records have not been
deduplicated against one another; do not use them as a current unique count.
Reconcile project identities and observed head SHAs against the 53-entry
census before reporting a refreshed-head numerator.

## Current-head refresh

| Project | Head observed | Latest visible change |
| --- | --- | --- |
| Mastodon | [6e5cee310ecb](https://github.com/mastodon/mastodon/commit/6e5cee310ecbff4af1d457b9d13fe56d67ac9112) | Oct. 19, confirmation email no longer redirects to the app. |
| BookWyrm | [67adbe9d5a98](https://github.com/bookwyrm-social/bookwyrm/commit/67adbe9d5a98) | Oct. 18, last-editor attribution merge. |
| NeoDB | [5a6fd10bd628](https://github.com/neodb-social/neodb/commit/5a6fd10bd628707299cfefbab74d55f4c6faaadd) | Current branch response; reachable history also includes the Oct. 16 dependency update and Oct. 14 cursor fix. |
| GoToSocial | [d02dc1533a89](https://codeberg.org/superseriousbusiness/gotosocial/commit/d02dc1533a89aa71aed9235ececfc6676795693f) | Oct. 19, tolerate non-JSON responses in the admin AP-URL debug view. |
| Hubzilla | [90abe130676b](https://framagit.org/hubzilla/core/-/commit/90abe130676baba73e34c8c3bccd082e9b688a5a) | Oct. 15, group-root filtering change. |
| Manyfold | [9a747df047d3](https://github.com/manyfold3d/manyfold/commit/9a747df047d3) | Oct. 19, dependency merge. |
| PeerTube | [1e499b13d1ef](https://github.com/Chocobozzz/PeerTube/commit/1e499b13d1ef) | Oct. 16, translation update. |
| Mobilizon | [f2590486f6ee](https://framagit.org/kaihuri/mobilizon/-/commit/f2590486f6ee) | Sept. 30, release preparation. The census GitHub URL returned 404; Framagit is the reachable source. |
| Funkwhale | [5a324385ba00](https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/5a324385ba00) | Oct. 18, translation update. |
| Forgejo | [cf64767a1e4a](https://codeberg.org/forgejo/forgejo/commit/cf64767a1e4a) | Oct. 19, dependency update. |
| Friendica | [ec809e9222fd](https://github.com/friendica/friendica/commit/ec809e9222fd) | Aug. 16, integration-test and image changes. |
| Friendica addons | [ca420749a8df](https://github.com/friendica/friendica-addons/commit/ca420749a8df) | Aug. 5, OpenID Connect addon merge. |
| Misskey | [70ac647faa6e](https://github.com/misskey-dev/misskey/commit/70ac647faa6e) | Oct. 17, dependency update. |
| Pixelfed | [080b81e97e04](https://github.com/pixelfed/pixelfed/commit/080b81e97e04) | Oct. 19, staging/compiled-assets merge. |
| WordPress ActivityPub | [dc3aa666763d](https://github.com/Automattic/wordpress-activitypub/commit/dc3aa666763d8aefdd6a0fe185066c83a3e4a7b) | Oct. 19, summary generation around the `<!--more-->` marker and Details blocks. |
| WriteFreely | [5d1bc057e86a](https://github.com/writefreely/writefreely/commit/5d1bc057e86a) | Sept. 28, IPv6 transition-address federation guard. |
| snac2 | [0c4f33b24c41](https://codeberg.org/grunfink/snac2/commit/0c4f33b24c41) | Oct. 17, release-note update; the preceding feature permits self-quotes. |
| NodeBB | [ba45dd7e4f46](https://github.com/NodeBB/NodeBB/commit/ba45dd7e4f46) | Oct. 19, database-search dependency update. |

## Patch dispositions

- **Mastodon:** reviewed the Oct. 19 confirmation-email patch and blocked-account/domain tab consolidation. These change Mastodon's app onboarding and settings UI, not ActivityPub behavior or a directly portable Unfathomably flow. No BE/FE change selected.
- **BookWyrm:** reviewed the status-interaction permission changes. Unfathomably checks visibility before favorites and boosts in `Pleroma.Web.CommonAPI`; follower/following queries also exclude inactive or deactivated users. No duplicate guard added.
- **NeoDB:** reviewed the malformed podcast cursor fix and signed actor refresh. Cursor parsing is a NeoDB REST-list concern. Signed remote-object GETs are already supported by Unfathomably's configurable object-fetch path, including a narrowly constrained signature-authentication retry; unconditional signing would change privacy and peer-observation behavior. No change selected.
- **Funkwhale:** reviewed OAuth scope validation and the cleanup migration. Unfathomably checks administrative scopes during authorization and token creation. Funkwhale's user-owned application model and destructive migration do not map directly; existing application rows were not altered.
- **Hubzilla:** reviewed the Link-shaped actor icon (`href`) patch. The corresponding shape is already present in the local ActivityPub actor test input, so no duplicate parser change was selected. Conversation Containers remain a separate protocol/security review item; wrapped `Add` activities must not be trusted without validating their ownership and nested activity provenance.
- **WordPress ActivityPub:** the new summary behavior is tied to WordPress Gutenberg blocks, post excerpts, and permalink rendering. Unfathomably's ActivityPub `summary` has different content-warning semantics, so the patch was not transplanted.
- **snac2:** its self-quote convention recognizes a literal `RE: <URL>` and emits quote fields only when the referenced status belongs to the same actor. Unfathomably already has structured quote fields and self-quote support; adopting the body-text convention would be redundant.
- **Mobilizon:** reviewed the remote-media downloader timeout/retry change. It raises the receive timeout to 60 seconds, the request timeout to 30 seconds, and retries five times. That can multiply slow remote work; no increase was made without local evidence that current bounded media jobs are dropping valid event images.
- **Manyfold, PeerTube, Forgejo, Misskey, Pixelfed, and NodeBB:** the refreshed heads were maintenance, translation, compiled-asset, or database-search/registration changes. These head checks are not a substitute for reviewing every intervening patch.
- **Wanderer:** the earlier singleton-book-cover guard is an additional direct `BookCatalogue.put_fields` input normalization. General incoming attachment normalization already handles singleton maps, so this guard should be understood as projection hardening, not evidence of a missing generic inbox normalizer.

- **GoToSocial:** the Oct. 19 head and its three new commits were refreshed in Batch 36. The debug-view parser now preserves non-JSON response bodies, a migration logs before a potentially slow update, and the Let's Encrypt listener uses IPv6-safe host/port formatting. None maps to an established BE/FE defect in this pass. The Oct. 14 FTS overhaul was already reviewed in the Oct. 18 checkpoint and is not counted again. Earlier auth, account-domain, and media candidates were checked for applicability in Batch 36; those checks did not establish a local gap.

## Local change and qualification

The canonical BE now normalizes a bare attachment map in native book-cover
projection, with a regression case and an Unreleased changelog entry. The
focused source files pass `mix format --check-formatted`. The focused Mix test
did not reach assertions: native Windows compilation stopped in the existing
`:majic` dependency because `arpa/inet.h` is unavailable. WSL is not installed,
and no toolchain was installed for this audit. The regression remains
unqualified and has not been deployed.

The existing `erl_crash.dump` was preserved. No live nodes or migration
controls were changed.

## Remaining work

Deduplicate source-head observations against the 52-repository commit-audit
denominator before reporting refreshed or remaining counts; the adjacent
October 19 records currently disagree. Continue reviewing non-maintenance
commits at patch level. Retain FediGroups as a hosted behavior lane and keep
the unrelated repository candidate excluded unless the service operator
confirms the mapping. Resolve the Linux-native qualification path for the book
projection regression before claiming it passes. This audit is ongoing.
