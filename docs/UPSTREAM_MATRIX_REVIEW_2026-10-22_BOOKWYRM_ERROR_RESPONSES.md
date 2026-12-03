# BookWyrm error-response review: 2026-10-22

Reviewed upstream merge commit: `7962f57cee2261998c77346fbea557032e1b372c` (BookWyrm PR #4134, merged 2026-09-07).

The change repaired URL matching for series ActivityPub requests and corrected custom error responses that rendered an error page with HTTP 200. It also covered unauthenticated series views and `.json` path handling.

Unfathomably's comparable static fallback sets HTTP 404 for missing routes, including `.json` and webmanifest misses. The reviewed local branch already has the relevant status behavior, so no code change is warranted from this commit. This is a supplemental release-commit review, not a distinct current-matrix-head receipt.

Sources: [BookWyrm PR #4134](https://github.com/bookwyrm-social/bookwyrm/pull/4134), [BookWyrm merge commit](https://github.com/bookwyrm-social/bookwyrm/commit/7962f57cee2261998c77346fbea557032e1b372c).
