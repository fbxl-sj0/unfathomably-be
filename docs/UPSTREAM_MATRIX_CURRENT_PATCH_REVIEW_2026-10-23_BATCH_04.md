# Current matrix patch review, BookWyrm, 2026-10-23

## Review boundary

- Repository: `bookwyrm-social/bookwyrm`, branch `main`.
- GitHub REST API head observed during this review: `45c86b12d3475e1a0a52ccd25d40b1973a41f367`, dated 2026-10-21 16:46:21 UTC.
- The latest 15 commits were screened by SHA, subject and date. Patch-level review in this batch covered the author-search change and the shared-list filter change below, plus the current `v0.9.3` read-through authorization behavior.
- This review does not advance the 51-project head tally or the aggregate distinct-commit tally until the saved full-ref snapshot and missing prior receipt are reconciled.
- The legacy Native API/UI ledger is independent. Its latest canonical receipt, Batch AL, records 1,378 dispositioned / 34 open / 1,412 total; no legacy row was changed here.

## Relevant upstream findings

- `51bb0dbdec259c2b8f3471f5beb6333f532b5c39` adds edition author names to BookWyrm's shared-list search fields. Unfathomably's local Books library search already searches author alongside title, subtitle, ISBN, format, OCLC, ASIN/AASIN, ISFDB and book URI. No FE change was needed.
- `61ab7b8cbe070c61d38fed8761b8d3ece9d5a0e9` adds filter and sort controls to BookWyrm's shared book-list page, including list name, edition, author, ownership/saved/followed state and ordering. Unfathomably currently exposes personal reading shelves, not BookWyrm's shared-list product, so porting these controls would be a mismatched workflow rather than useful compatibility.
- Current `main` head `45c86b12d3475e1a0a52ccd25d40b1973a41f367` is a locale merge; no application behavior change is indicated by its commit subject or changed history.

## Authorization review

GitHub Advisory `CVE-2026-86113` describes an IDOR in BookWyrm versions through 0.9.1: `edit_readthrough` loaded a reading record by client-supplied row ID alone. The `v0.9.3` handler now queries by both authenticated `request.user` and record ID.

Unfathomably's shelf API has a different, already owner-scoped shape. The controller takes the actor from `conn.assigns.user`; writes and removals pass that user into `BookShelfEntry`; the model locks and fetches by `(user_id, book_uri)`. The API accepts a canonical book URI rather than a mutable row ID. No corresponding cross-account defect was found.

Added a controller regression test where a second reader adds and removes the same book URI, then verifies that the original reader's shelf, progress and progress mode remain unchanged. This is defense-in-depth coverage, not a product behavior repair.

## Changed files and qualification

- `test/pleroma/web/mastodon_api/controllers/book_shelf_controller_test.exs`: added authenticated-reader isolation coverage.
- `CHANGELOG.md`: recorded the security regression coverage without claiming an existing defect was fixed.
- No FE source, dependency, migration, runtime configuration, or live node changed.
- The focused test and formatter have not yet been run in this batch. A previous BE qualification attempt was blocked before ExUnit by the `eblurhash` lock/checkout mismatch; its fallback then failed because the workspace path contains spaces in the `erlang.mk` dependency build. Avoid a full dependency rebuild until there is safe disk headroom and a path-safe runner.

## Sources

- Advisory: https://github.com/advisories/GHSA-4p9p-pq58-9cvp
- BookWyrm patched handler at v0.9.3: https://raw.githubusercontent.com/bookwyrm-social/bookwyrm/v0.9.3/bookwyrm/views/status.py
- BookWyrm author-search commit: https://github.com/bookwyrm-social/bookwyrm/commit/51bb0dbdec259c2b8f3471f5beb6333f532b5c39
- BookWyrm list-filter merge: https://github.com/bookwyrm-social/bookwyrm/commit/61ab7b8cbe070c61d38fed8761b8d3ece9d5a0e9
