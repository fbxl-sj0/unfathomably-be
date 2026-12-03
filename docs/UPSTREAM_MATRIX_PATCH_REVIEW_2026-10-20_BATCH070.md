# Federation matrix current-commit review: batch 70

Date: 2026-10-20

## Scope boundary

The current lane reconciliation defines 52 mapped source repositories. The
raw source census has 53 rows because it retains one rejected FediGroups
attribution candidate. Earlier 51-repository counts are superseded. The
1,412-entry Sep. 22-30 corpus contains unique repository/SHA identities, but
its review receipts are not fully joined: only 8 rows currently match the
partial SHA reference index. This is an evidence-reconciliation gap, not a
claim that the other 1,404 commits are unreviewed.

## Reviewed upstream changes

- Mastodon `9d7ab532917765467208d3dd9768fe2c70c9f4ea` adds max/min/since
  cursor constraints to the status-tag join for `any[]` timelines. The local
  query composes cursor restrictions on Activity rows before hashtag filters;
  this is not the same query shape as Mastodon's `statuses_tags` join. No SQL
  was copied without a query-plan comparison. Keep performance qualification
  open.
- GoToSocial current head `d02dc1533a89aa71aed9235ececfc6676795693f` only
  catches malformed JSON in an admin ActivityPub URL debug screen that the
  local FE does not have. No port.
- GoToSocial search commit
  `49d891062d746a17654f364b3b914b72bd393104` adds many search operators and
  engine-specific full-text indexes. Local search already supports reply,
  sensitivity, local/remote, media type, poll, and author filters, with
  PostgreSQL fallback for filters not represented in Meilisearch. The
  full-text/indexing rewrite is not transferable. The `relation:following` and
  `relation:followers` operators were missing and are now implemented as
  accepted-relationship subqueries in the existing PostgreSQL search path.
- Misskey PR #18023, merged as `fda33f778005141c247cdd2c1569505a03200f1f`,
  fixes Move processing when the destination is local and its URI field is
  null. Local Move processing compares canonical `User.ap_id` values, checks
  the destination's `alsoKnownAs`, and migrates only opted-in local followers.
  Existing inbound-Move regression coverage exercises a remote origin and
  local destination, so no duplicate Move implementation was added.
- NodeBB and Wanderer current-head dispositions remain in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_NODEBB_WANDERER.md`; neither
  supplied a duplicate local compatibility patch.

## Implementation

The GoToSocial-inspired relationship filters use bounded database-side
subqueries over accepted follow rows. The Meilisearch adapter delegates them to
the existing PostgreSQL path rather than returning unfiltered hits or adding
relationship state to the external index. The API search descriptions now
advertise both operators.

No tests, builds, lint, or deployment were run for this batch. Qualification
remains open.

## Remaining

- Reconcile the 52 mapped source repositories against current-head and
  patch-review receipts by stable repository URL and full SHA. This batch does
  not establish a global reviewed/open total.
- Continue the still-open current-head comparisons across the matrix.
- Compare the Mastodon hashtag cursor change against representative PostgreSQL
  query plans before selecting any optimization.
- Reconcile the 1,412 historical commits against review receipts before
  publishing a global commit completion count.
