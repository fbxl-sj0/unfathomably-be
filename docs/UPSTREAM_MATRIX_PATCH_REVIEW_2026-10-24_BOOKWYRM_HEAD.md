# BookWyrm current-head review

Review date: 2026-10-24

## Exact upstream changes reviewed

- Current head: [3277c68e76d4c5a14ae94b2bd55bab8faa7ba784](https://github.com/bookwyrm-social/bookwyrm/commit/3277c68e76d4c5a14ae94b2bd55bab8faa7ba784), merging the Pillow 12.3.0 to 13.0.0 update from [aa089c0970074a227d9d5ceed8831061957e86aa](https://github.com/bookwyrm-social/bookwyrm/commit/aa089c0970074a227d9d5ceed8831061957e86aa).
- Recent workflow change: [0311933ce2bbae7a6c77f8bf6f6e8d2ac0eae4b0](https://github.com/bookwyrm-social/bookwyrm/commit/0311933ce2bbae7a6c77f8bf6f6e8d2ac0eae4b0), adding search within curated lists by book title, author, physical format, and bibliographic identifiers.

## Disposition

The current-head change is a Python dependency update. The canonical BE and FE dependency manifests inspected in this pass do not declare Pillow, so this version change has no direct local dependency to update and no BE/FE source change is warranted.

BookWyrm's list-search workflow is a useful product comparison, but its curated-list query is not the same data model as Unfathomably's federated personal shelves. Local catalogue and native-book search exist; this pass did not establish that a query can search across a user's complete personal library. Keep that as an open Books workflow comparison rather than claiming parity or transplanting BookWyrm's Django query directly.

No tests, source changes, or deployments were made for this review. This receipt does not close the full BookWyrm current-head audit or the broader matrix.

## Search-within-saved-shelves follow-up

Reviewed the upstream list-search merge `0311933ce2bbae7a6c77f8bf6f6e8d2ac0eae4b0` directly. BookWyrm adds a `q` filter before pagination across edition title, authors, physical format, ISBN-10/13, OCLC, ASIN/AASIN, and ISFDB. The existing Unfathomably FE already provides search and sorting in the reader's personal/public book shelves; the focused `book-shelf-control.workflow.test.tsx` run passed 12/12 tests, including search by OCLC number and physical format and reset on account change. No source patch is warranted from this commit. The test did not exercise a large library across the 50-item display boundary, so it does not establish large-library pagination/search behavior. No BE/FE deployment or changelog change was made.

Boundary follow-up: added a workflow case with 51 returned shelf entries and a search for the 51st. The focused FE run passed 13/13 tests, including this case. This verifies the FE can search beyond its initial 50-item display chunk when the backend includes the entry in the response. It does not prove the BE endpoint returns an unbounded or fully paginated library, so that API-level limit remains a separate question.
