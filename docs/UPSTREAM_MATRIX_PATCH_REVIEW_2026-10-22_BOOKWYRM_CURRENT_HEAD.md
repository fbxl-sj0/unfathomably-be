# BookWyrm current-head patch review (2026-10-22)

## Scope and exact head

- Repository: `bookwyrm-social/bookwyrm`, branch `main`.
- Head inspected: `45c86b12d3475e1a0a52ccd25d40b1973a41f367`, committed 2026-10-21 16:46:21 UTC.
- Reviewed the latest 12 commits and the merged pull-request patches below, plus the BookWyrm authorization advisory and its affected readthrough handler.
- Primary source: <https://github.com/bookwyrm-social/bookwyrm/commit/45c86b12d3475e1a0a52ccd25d40b1973a41f367>.

## Patch dispositions

- PR #4223, `Sort and filter lists`: `90bcd0da84c40ddb5876cc01436b32b402c7241f`, `81d5f402fe5c6b5f7c65e01940a294bfd7e9c1a3`, `4f907d1d2158e06c40e87d37b39a3ebaf81e7fb7`, `47b22d9bd955aa532fbcedbfb1987efcc89b72d6`, `02bf7bf1df97e4530919f7f02e97f359ba911e53`, `b833ecee7cd03ed5028f771eb51b73e315bc093c`, `e87e1f45dc5d42f297019c9e4eddbdccdec84970`, and `53f3e7bc102da698c1ff327527d8d0c63503469b`. BookWyrm adds name/author/edition filters, sort order, and authenticated-user scopes for owned/saved/followed lists. Unfathomably has no corresponding federated BookWyrm-list entity. Its book catalogue already supports record search and its user shelves have sorting/pagination; no safe direct backend port follows from this list-specific implementation.
- PR #4225, `Adds search within a list`: `21ed0e7e8c18fe4f89d0a95d8a87f622891a6dbc`, `7059c87be63eb5669b636537c1e6d5162ce4dbda`, and `51bb0dbdec259c2b8f3471f5beb6333f532b5c39`. The search covers edition titles, authors, ISBNs, and related identifiers within a collaborative list. Existing catalogue search already covers books and authors; there is no equivalent collaborative list. A search over a user's own library may be useful future FE work, but this patch does not justify changing the federated API.
- PR #4240, `Deduplicate book superlative rating counts by user`: `3b740de3e99be466181cbb62a9bdfc789cd9f55a`. It excludes duplicate reviews by the same person from BookWyrm's local rating aggregates. Unfathomably's current native book workflow has no equivalent server-generated superlative/rating aggregation, so no port.
- PR #4244, `Redirect to book or user page when deleting a status from its own page`: `7087253552116a2588020becd5b3bc1fb3ad2161`. This repairs a Django server-rendered referer redirect after deletion. Unfathomably's FE handles status deletion through its SPA/API flow, so the redirect patch is not equivalent.
- PR #4137, `Remove user from Series`: `99a3e637741591cfbdea14b0f77e57621f0ced15` (with related test and migration commits `066997d933aaa476cebfff1f966206470e9874a8`, `17fcfdf61eb8ecb044d64640eb7eec9f9e2ef4cb`, and `4ea6f678bee12721b88b498820b0cccdb95a5868`). BookWyrm makes a shared Series a global catalog object instead of attributing the series itself to one user. Unfathomably currently carries series name/number as book metadata and does not model a separate federated Series object; do not imitate this migration. A first-class series workflow is a separate product gap, not a safe patch-level backport.
- PR #4245 bumps BookWyrm's Python `aiohttp` pin from 3.14.3 to 3.14.4 (`c70eadae7d697950bbb616657ab39c54ef2ffff7`). This is stack-specific and does not change our Elixir HTTP client.
- PR #4247 is locale-only (`e3cb274777fbf983238955518676175c4ad6abf9`); no runtime or protocol behavior to port.

## Authorization advisory signal

GitHub Advisory `GHSA-4p9p-pq58-9cvp` / `CVE-2026-86113` reports that BookWyrm through 0.9.1 lets an authenticated user alter another user's reading progress by supplying a sequential ReadThrough ID. In the affected `edit_readthrough` handler, BookWyrm loads `ReadThrough` by the submitted ID without an owner predicate. Advisory: <https://github.com/advisories/GHSA-4p9p-pq58-9cvp>. The broader BookWyrm access-permissions PR #4148 concerns status interactions, status-edit visibility, federation administration, and session logout; it is not evidence that this ReadThrough issue is fixed.

No equivalent defect was found in Unfathomably's distinct shelf-entry path. The Mastodon controller passes the authenticated user to `BookShelfEntry.put`; the write explicitly sets `user_id` from that user, while row lookup/locking is scoped by `user_id` plus `book_uri`. Existing regression `test/pleroma/book_shelf_entry_ownership_test.exs` attempts a foreign `user_id` and confirms it cannot overwrite or remove the owner's entry. No source repair is warranted from this advisory.

## Result

- Current BookWyrm head and the selected behavior/security changes are reviewed; no BE/FE product code change is warranted in this batch.
- No tests, lint, build, deployment, or live-server mutation were run.
- This is one source-lane patch review. It does not by itself reduce the outstanding matrix reconciliation count; the remaining exact-head receipts and historical queues remain open.