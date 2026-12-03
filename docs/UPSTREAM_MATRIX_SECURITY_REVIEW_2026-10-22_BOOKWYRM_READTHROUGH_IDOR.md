# BookWyrm access-control review: 2026-10-22

Reviewed upstream merge commit: `f0aa5684a1a5d313a05aeccdfbca52ecac73a5b5` (BookWyrm PR #4148, merged 2026-09-09).
Security signal: CVE-2026-86113 reports that BookWyrm through 0.9.1 allowed an authenticated user to alter another user's reading-progress record by changing a sequential ReadThrough ID.

The reviewed merge tightens authorization in several separate views: status interaction permissions, access to status editing, federation administration, and session logout. The useful architectural lesson is to enforce ownership/permission at the operation boundary and cover denied paths directly, rather than relying only on route visibility.

Unfathomably's local book-state write path does not accept a client-selected record ID. The Mastodon API controller passes the authenticated user into `BookShelfEntry.put/2` and `remove/3`; the persistence layer writes `user.id` and resolves an entry by the `(user_id, book_uri)` pair. This prevents the specific cross-user IDOR pattern described by the advisory. The local shelf model is not a one-to-one implementation of BookWyrm's historical ReadThrough records, so this finding does not establish safety of unrelated status-edit endpoints.

Disposition: no matching defect found in the reviewed book-shelf write path; no code change made. Keep user-scoped record lookup as an invariant. This supplemental security review is not counted as a distinct current-matrix-head receipt.

Sources: [BookWyrm PR #4148](https://github.com/bookwyrm-social/bookwyrm/pull/4148), [CVE-2026-86113 advisory](https://github.com/advisories/GHSA-4p9p-pq58-9cvp).
