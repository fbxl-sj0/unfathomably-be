# BookWyrm patch review: search within lists

- Repository: `bookwyrm-social/bookwyrm`
- Commit: `0311933ce2bbae7a6c77f8bf6f6e8d2ac0eae4b0` (merge PR #4225)
- Subject: Search within a BookWyrm list by book and author metadata
- Upstream time: 2026-10-21 16:31:00 UTC
- Disposition: applicable workflow pattern; partially adapted in Unfathomably FE.

BookWyrm adds query filtering over list titles, authors, ISBN identifiers, and
format metadata. Unfathomably's saved Worlds library is a different data model,
but had state filters without a way to find an already-saved item. The FE now
filters the current workspace response by title, subtitle, author, source host,
and object URI while preserving the selected workflow state. Search is local
and creates no activity or remote relationship.

This adaptation is limited to the existing 200-item workspace response and to
fields currently returned in the presentation map. It does not claim ISBN or
format search, full-library pagination, or parity with BookWyrm public lists.
Those require a separate metadata/API design if actual library sizes justify it.

Focused UI qualification is pending. No backend runtime change or production
deployment is included.
