# September 28 matrix follow-up: BookWyrm, NeoDB, Manyfold

This pass covers commits since 2026-09-20. It is a scoped review, not closure of
the wider matrix audit.

- BookWyrm: screened the 22 commit subjects returned through 2026-09-25.
  [7c86c75](https://github.com/bookwyrm-social/bookwyrm/commit/7c86c75bbaa4)
  makes rejecting an already-resolved follow request safe. Our corresponding
  Mastodon API action now returns a relationship on repeated rejection and
  removes an orphan pending relationship when no Follow activity remains.
  [5695056](https://github.com/bookwyrm-social/bookwyrm/commit/56950560c994)
  distinguishes works from editions in the book editor. A comparable library
  model and UI needs separate product work; it is not implied by this patch.
- NeoDB: screened 33 commit subjects through 2026-09-27. The remote JSON and
  terminal inbox changes in
  [ab72b65](https://github.com/neodb-social/neodb/commit/ab72b6521070)
  and [61cc6d7](https://github.com/neodb-social/neodb/commit/61cc6d7169f2)
  were compared with our ingress path. `JSONSafety.storable?/1` already rejects
  nested NUL values before enqueue or remote-object storage. Our object IDs are
  not constrained by NeoDB's fixed-length URI columns. Titled status content
  is already rendered separately from `spoiler_text`; no translation of
  [9ae4308](https://github.com/neodb-social/neodb/commit/9ae4308c1755)
  was needed.
- Manyfold: screened all 106 commit subjects returned since 2026-09-20 across
  two pages. The Fedipub standards update in
  [67e2bd3](https://github.com/manyfold3d/manyfold/commit/67e2bd3565c1)
  does not need a duplicate implementation: server-actor WebFinger discovery
  (FEP-d556) and actor capability metadata (FEP-844e) already exist locally.
  The uploaded-model permission change in
  [3469569](https://github.com/manyfold3d/manyfold/commit/346956925dc1)
  does not map directly to our native model creator, which does not accept
  creator or collection ownership assignments from the upload request.

- Pixelfed: screened 380 commit subjects returned since 2026-09-20. The
  private-post backfill, blocked-mention, blocked-boost, pinned-post visibility,
  and NULL reply-count fixes were compared with corresponding local guards.
  [710bdb8](https://github.com/pixelfed/pixelfed/commit/710bdb899a)
  exposed a related local gap: authenticated visibility checks for a preloaded
  ActivityPub object trusted the activity envelope alone. Both are now checked
  by the shared visibility helper, with regression coverage for a public
  envelope around a followers-only object.

## Follow-up from the 2026-10-18 current-commit review

NeoDB's journal-language picker lesson from
[PR #1972](https://github.com/neodb-social/neodb/pull/1972) is now reflected in
the native composer: book reviews and cultural posts can explicitly select the
language of their text, and that choice survives local draft recovery. The BE
passes the choice through `ActivityDraft`; book resource language remains
separate in catalogue metadata and `inLanguage`. The follow-up is source-only;
qualification and deployment remain outstanding.

Pending: patch-level review of unexamined commits from these projects and the
rest of the matrix. Subject screening is not a completed audit. Funkwhale's
official GitLab commit view remained blocked by its anti-bot challenge in this
pass.
