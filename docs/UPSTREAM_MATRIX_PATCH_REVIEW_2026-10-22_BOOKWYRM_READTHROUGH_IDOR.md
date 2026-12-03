# BookWyrm read-progress ownership review

## Upstream signal

GitHub Advisory `GHSA-4p9p-pq58-9cvp` describes CVE-2026-86113: BookWyrm
through 0.9.1 allowed an authenticated user to change another user's reading
dates and progress by supplying a sequential `ReadThrough` ID to
`edit_readthrough`. The affected handler loaded the row by ID and then wrote
request fields without checking that the record belonged to the authenticated
user.

Sources:

- https://github.com/advisories/GHSA-4p9p-pq58-9cvp
- https://github.com/bookwyrm-social/bookwyrm/blob/v0.9.1/bookwyrm/views/status.py

## Unfathomably comparison

The book-shelf API passes the authenticated user to `BookShelfEntry.put/2` and
`BookShelfEntry.remove/3`. Writes derive `user_id` from that user rather than
from request attributes, and the API identifies entries by book URI instead
of accepting a shelf-entry ID. No matching cross-account write path was found
in the inspected implementation.

Added `test/pleroma/book_shelf_entry_ownership_test.exs` to attempt a write
with forged `id` and `user_id` attributes, then remove the attacker's own
entry and confirm the original owner's progress remains unchanged.

## Disposition

- Production port: not indicated by the inspected code.
- Regression coverage: added; not executed in this Windows environment.
- Remaining qualification: run this focused test in the Linux BE test runner.
