# BookWyrm access-permission follow-up - 2026-10-18

BookWyrm PR [#4148](https://github.com/bookwyrm-social/bookwyrm/pull/4148),
merged as `b3a1dbbdb18a60d62f81ddf12790051e27dccef9`, hardens several
object-level permission boundaries. Its favourite, unfavourite, boost, and
unboost views check that the requested status is visible to the caller; status
edits, readthrough edits, session logout, and federation administration also
bind the target to the appropriate owner or permission.

The canonical BE already checks visibility for repeat, favourite, and
unfavourite. The corresponding unrepeat path resolved the target and removed
the caller's Announce without checking whether the target remained visible.
`CommonAPI.do_unrepeat/2` now applies the same visibility predicate and returns
not-found for an inaccessible target, avoiding an object-existence distinction.

This is a focused patch-level integration, not completion of the wider
BookWyrm or matrix audit. No tests, build, or deployment were performed here;
the change remains unqualified.
