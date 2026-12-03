# Current matrix head refresh and patch review, Batch 08

- Review date: 2026-10-23.
- This workstream is separate from the legacy Native API/UI ledger. The latest
  canonical ledger checkpoint is 1,392 dispositioned / 20 open-revalidation /
  1,412 total; no legacy row changed here.
- Ref baseline: `UPSTREAM_MATRIX_HEADS_20261023T023415Z_RESUME.csv`, 54 refs.
- Live refresh: 52 refs resolved from provider APIs or read-only smart HTTP;
  9 advanced, 43 unchanged, and 2 unresolved. Friendica addons and Sharkey
  returned anti-bot HTML instead of branch data. FediGroups, microblog.pub,
  and Pleroma were independently confirmed unchanged over smart HTTP.
- Commit comparison found 46 commits across the 9 advanced refs. A targeted
  search of existing Markdown receipts found exact-SHA entries for 15 of them;
  31 had no exact-SHA receipt in that corpus. Missing receipt is not itself a
  disposition, so those commits remain in the review queue.

## Advanced refs

| Project | Current head | Review note |
| --- | --- | --- |
| Discourse | `a64dc185f042d17b1786766856b5627376c1e806` | Preserves the changed search term when URL query and search type change together. The FE uses explicit submitted Redux search state rather than the same Ember observer sequence; no equivalent regression was identified. |
| dokieli | `74cedf2bca437f806175a708de3f2a00574e4295` | Profile annotation visibility/encryption controls are application-specific. |
| Forgejo | `1d9703c28a34dd8e35b37703cd4fa4d320da63d2` | Prior receipts cover skipped-step logs and pull-ref deletion behavior; no direct product analogue identified. |
| Lemmy | `92e077b5586edc9aa4659481cad334988162ece9` | Adds `id` as a stable tie-breaker after comment sort keys. Local directory active ordering had only `last_status_at`; fixed below. |
| Manyfold | `095a74bc72c5097a5bb6a155a079b889909325c7` | Merge includes Browserslist data refresh. Yarn updated five compatible dataset packages; its output did not show Browserslist itself changing. |
| Mastodon | `aafbc4b6b64bf503d8178823d2b9f36f1f010e3f` | Existing receipts cover the Redux DevTools and dependency changes, including the UTS-58 behavior review. |
| Misskey | `2dd2e114b72dc256bdfa0ce88a8387f5cf6bd348` | Changelog-only commit; preceding URL normalization behavior is implemented in BE, with its focused test still unqualified on this Windows environment. |
| WordPress ActivityPub | `7dc8a6d66f83b599f9e37922071c914a6c735509` | Theme-font adjustment is WordPress block UI-specific. The preceding underscore-hashtag patch is already covered locally. |
| Hollo | `55879f5beb58c7ce604b13e3897cf596f058f0ca` | Includes acceptance-test HTTPS and redirect protections. This is a test-harness hardening candidate; no product transport change is inferred from this commit. |

## Implemented from the current patch review

- Added `u.id` descending after `last_status_at` in active directory ordering,
  following the same deterministic tie-break principle as Lemmy.
- Added a regression that requests adjacent one-item pages when two users have
  the same `last_status_at` and asserts the pages contain distinct, stable IDs.
- Updated BE `CHANGELOG.md` and `changelog.txt`.
- The test has not yet been run. No build, full test suite, or deployment has
  occurred in this batch.

## Remaining

- Patch-review the 31 commits that lack exact-SHA receipts, prioritizing
  behavior/security changes over translations, merge-only commits, and
  routine dependency maintenance.
- Resolve Friendica-addons and Sharkey current refs through an authoritative
  provider response; do not treat anti-bot HTML as a branch result.
- Run focused BE and FE qualification after the current patch batch. The
  existing BE URL-normalization candidate remains unqualified because the
  Windows dependency compile lacks `arpa/inet.h`.
- No live server was changed.

## Primary patch sources

- Lemmy pagination: <https://github.com/LemmyNet/lemmy/commit/92e077b5586edc9aa4659481cad334988162ece9.patch>
- Discourse search: <https://github.com/discourse/discourse/commit/a64dc185f042d17b1786766856b5627376c1e806.patch>
- Hollo test transport: <https://github.com/fedify-dev/hollo/commit/4e7ea63045f46da3cd92692aa47a3e3f3b7f972a.patch>
- Manyfold browser data: <https://github.com/manyfold3d/manyfold/commit/bea4de3cae0edff2b3ff1f4075cafd69243c650f.patch>
