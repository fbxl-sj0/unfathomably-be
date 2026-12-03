# Federation matrix continuation: quantified queue and dispositions

This note records one source-head reconciliation and several exact patch
dispositions. It is not a claim that the full matrix audit is complete.

## Current scope and queue

- The behavior matrix contains 52 lanes: 51 source-backed lanes and one
  behavior-only lane. All 51 source-backed identities now have a resolved
  source-head mapping. Head mapping is not equivalent to patch review.
- The saved Sep. 22-30 window contains 1,412 unique repository/SHA identities
  across 33 projects, with no duplicate identity rows. Every row has a
  nonblank disposition, but the disposition field does not prove patch-level
  review.
- The partial SHA reference index has 218 unique entries, 189 with at least
  one review-document pointer, and only 8 SHA matches in this 1,412-identity
  window. Therefore 1,404 rows currently lack an indexed review pointer. That
  is an evidence-reconciliation count, not a claim that all 1,404 are
  unreviewed.
- Two separate Mastodon windows have 202 explicitly open commit items: 89 of
  103 in the Oct. 13-20 window and 113 of 119 in the 2025 window. These are
  separate from the Sep. 22-30 corpus and must not be added to it as if they
  were one deduplicated queue.
- A separate 206-item API/UI checklist remains unvalidated and is excluded
  from the actionable commit count until its inventory is revalidated.

## Patch and head dispositions

- SourceHut smart Git advertised `refs/heads/v2` as HEAD at
  `9c8693ea555d6363c8e56798df640489fa6b4f44`. The commit, "Quick hotfix for
  retries," changes a locally maintained retry-limit equality check to a
  greater-than-or-equal check. No direct runtime port was selected: the local
  federation retry lifecycle is Oban-managed, so the source patch's counter
  semantics are not interchangeable without identifying an equivalent local
  counter path.
- Mobilizon head `f2590486f6ee056f01fa05412a16f9a08c65357e` (Sep. 30, 2026) is
  release preparation: package-version and snapshot-fixture updates only. No
  runtime change was selected.
- The WordPress bare-string attachment-preview candidate is already covered
  by `Transmogrifier.fix_attachments/1` and the focused
  `attachment_limit_test.exs` case "normalizes a bare HTTP attachment URL".
  The candidate is closed as existing behavior, not counted as a new fix.
- The recent 16-commit slice consequently has 15 resolved/dispositioned items
  and one remaining partial product candidate: GoToSocial's search operators
  beyond the already-supported locality and media filters.

## Next work

1. Reconcile the 1,404 missing index pointers by exact repository/SHA against
   patch-review documents before publishing a global reviewed/open count.
2. The GoToSocial `from:` author-search candidate is already implemented in
   the current BE. The follow-up review note records parser, PostgreSQL,
   Meilisearch fallback, and existing test evidence; the focused test was not
   run in this pass.
3. Continue the separately counted Mastodon windows without merging their
   denominators into the Sep. 22-30 corpus.

The SourceHut project reference is `https://git.sr.ht/~tsileo/microblog.pub`;
the Mobilizon source is `https://framagit.org/kaihuri/mobilizon`;
the GoToSocial review source is
`https://codeberg.org/superseriousbusiness/gotosocial/commit/49d891062d746a17654f364b3b914b72bd393104`.

## Focused qualification update

- Mastodon composer warning candidate `c9f4bb23ea528f7613adb81356848a22a60af0ea`
  is closed by existing FE behavior. Drafts persist during ordinary navigation;
  `beforeunload` warns only when a non-empty draft cannot be stored.
- `src/features/compose/editor/draft-lifecycle.test.tsx` passed 7/7 with the
  pinned Yarn 4.18.1 and the repository's installed dependencies. No ordinary
  navigation prompt or product-source change was needed.
- The Mastodon 103-commit corpus is unchanged. Its row-level disposition note
  conflicts with an older aggregate split, so do not update full/partial/open
  totals until the exact SHA join reconciles the rows.
