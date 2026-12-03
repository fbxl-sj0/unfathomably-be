# Upstream Matrix Patch Review - Batch 75: BookWyrm

Date: 2026-10-20

## Dispositions

- BookWyrm PR [#4057](https://github.com/bookwyrm-social/bookwyrm/pull/4057)
  filters inactive accounts from follower and following collections. This is
  already covered locally: `Pleroma.User.get_followers_query/2` builds its
  query with `is_active: true`, and `get_friends_query/2` uses
  `deactivated: false` (`lib/pleroma/user.ex`, lines 2311-2350). The ActivityPub
  collection renderer obtains both page results and counts from those shared
  queries, so the filter applies consistently to the collection and its count.
  No code change is needed.
- BookWyrm PR [#4054](https://github.com/bookwyrm-social/bookwyrm/pull/4054)
  excludes users who block books mentioned in a status or its thread. That
  behavior depends on BookWyrm's per-book blocking preference and is not
  directly portable: Unfathomably has no equivalent book-block preference or
  relationship model. Do not approximate this using account blocks, which
  would change unrelated visibility semantics.

## Relation to current-head review and matrix accounting

These two BookWyrm PRs are supplemental commit dispositions. The current-head
review is recorded separately in
`UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_BOOKWYRM.md`; this supplement does not
close the lane a second time or independently advance the latest-head count.

The canonical lane reconciliation defines 52 behavior lanes and 52 mapped
source repositories. Its raw source census has 53 rows because it also records
one rejected FediGroups attribution candidate. The earlier 51-repository
accounting and the derived `5/51` and `46 remaining` figures are withdrawn:
they do not reconcile with that authoritative denominator. Reconstruct the
aggregate from per-repository head and patch receipts before publishing a new
reviewed or remaining numerator.

The 1,412 historical commit rows across 33 repositories are a separate audit
inventory; their exact reviewed-SHA numerator remains unreconciled. The
Mastodon 2026-10-12 through 2026-10-20 review also remains a separate,
overlapping inventory and must not be added to the matrix count. The earlier
Manyfold note records its latest-head lookup as unresolved; recheck it during
the repository-by-repository head reconciliation.

This batch changes no runtime code and requires no deployment. No tests were
run because the outcome is a source-backed review disposition, not an
implementation change.
