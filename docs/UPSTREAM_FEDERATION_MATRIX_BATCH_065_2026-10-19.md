# Federation matrix patch review: BookWyrm, NeoDB, and Manyfold (batch 65)

- Refreshed current GitHub heads since the October 1 snapshot for BookWyrm,
  NeoDB, and Manyfold. Five recent commits were enumerated for BookWyrm and
  Manyfold; four were returned for NeoDB. Manyfold's sampled changes were
  dependency updates, with no behavior patch selected for this batch.
- Patch-reviewed BookWyrm's `fad15e4baccadc44582d13c6042fbdfb4499e452` fix for
  incomplete Work/Edition suggestion records. It guards missing default
  editions and filters suggestion rows without editions. The affected Django
  merge/suggestion ORM path has no direct local equivalent established here;
  do not treat this review as proof that every native book path is complete.
- Re-reviewed BookWyrm's actorless Series change at
  `167fbe0c5814dbfd64ebba8c236ddaa6bb32a931`. Unfathomably already accepts
  actorless Series through its native object pipeline and has focused coverage;
  no duplicate source change was made.
- Patch-reviewed NeoDB's malformed podcast cursor fix at
  `46d9c4251f98cd04ccf616518190903d54bcae9f`. Its timestamp-based `last`
  parameter is not used by our keyset-ID collections; local integer-ID
  pagination already casts the ID type, and no equivalent timestamp cursor was
  identified.
- Patch-reviewed NeoDB's signed identity refresh at
  `a945c3fa09b6a69e20daceb345d2de36700987b0`. The local ActivityPub object
  fetcher already has bounded signed-fetch fallback after a recognized
  signature-authentication failure; no unconditional signature disclosure was
  added to ordinary actor refreshes.
- These are scoped comparisons, not full source-history audits. No BE source
  change, test run, or deployment is claimed.
