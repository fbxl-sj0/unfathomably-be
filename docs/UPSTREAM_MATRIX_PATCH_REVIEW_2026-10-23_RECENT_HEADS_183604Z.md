# Current upstream matrix patch review, 2026-10-23

Snapshot: `UPSTREAM_MATRIX_HEADS_2026-10-23T183604Z_AFTER_BW.csv`.

This is a scoped review of recent changed heads, not a completed 52-lane
current-head audit. The historical 1,412-row ledger remains separate. Matrix
progress is not represented as a fraction until reviewed SHAs are joined to
the exact current refs.

## Dispositions

### Discourse

- Head: `eafa0d1225af9f7a1f1d077a807d055c86ce8b9d`, “Hide empty notification
  filters in the user menu.”
- The change provides a stable snapshot of all available notification types,
  including read notifications, and updates the snapshot through the user
  notification stream. This prevents empty tabs from cluttering the menu while
  avoiding tab movement during an open menu.
- Unfathomably FE's notification filter bar currently builds its filters
  without an all-history availability summary. Hiding filters based only on a
  loaded page could conceal older notification categories. A safe equivalent
  would require a per-account availability contract and stream update behavior
  shared by BE and FE. No partial-page heuristic was added; retain this as a
  UX candidate rather than claiming a port.

### Misskey

- Head: `fa478ce762a8b55ab14ed90f7b04f803a289a006`, review fixes for 2026.10.1.
- The announcement auto-archive fix consumes the row returned by
  `UPDATE ... RETURNING` instead of issuing a follow-up read that can observe a
  stale replica. The remaining changes are a behavior-preserving local-only
  reaction predicate refactor, more explicit account-age approval naming, and
  regression-test cleanup/additions. No matching replica-dependent
  announcement scheduler was established in the local BE path, so no blind
  translation of the TypeORM fix was made.
- The new percent-encoded prohibited-word cases are already covered locally:
  `Pleroma.Web.ActivityPub.MRF.KeywordPolicy` decodes URL escape runs before
  matching, with tests for encoded keywords and Unicode display domains in
  `test/pleroma/web/activity_pub/mrf/keyword_policy_test.exs`.

### Lemmy

- Head: `9b9e1dfad183994a814ab6bf4cc2d2badc7b057a`, dependency and API
  compatibility update.
- The scoped review found Rust/TLS dependency updates, manual compatibility
  changes for the upgraded dependencies, and removal of Lemmy's Webmention
  sender. Unfathomably has no Webmention dependency or implementation in its
  Mix source/lock/config, and the Rust crate updates have no direct package
  counterpart. No code was copied. This large, dependency-led patch remains
  scoped rather than certified as a complete line-by-line source review.

### Fedify

- Head: `4648c04e91cb2911fb5dc740c887476d11db6f9c` (2.4.5 release head).
- The reviewed security finding is DNS rebinding against WebFinger SSRF
  validation: validating a hostname before a later independent DNS lookup does
  not pin the socket to an admitted address. The Fedify patch adds runtime
  connection pinning. See [Fedify advisory GHSA-r48c-xx2h-fv4g](https://github.com/fedify-dev/fedify/security/advisories/GHSA-r48c-xx2h-fv4g).
- The local WebFinger fetch uses `Pleroma.HTTP` with the federation pool and
  `public_only: true`. Existing adapter-level wire tests cover public-first,
  private-second DNS answers, late request rewrites, original TLS authority,
  numeric proxy destinations, and Tor remote-DNS behavior across the supported
  paths. The specific DNS-rebinding gap is therefore already addressed here;
  no duplicate source change is justified.
- This is a scoped review of the SSRF finding, not a complete patch-level audit
  of every change in the release head. Keep the Fedify lane open for the
  remaining relevant release changes.

## Inventory and next work

- The corrected current matrix inventory is 52 behavior lanes and 52 mapped
  repositories, represented by 53 ref rows because Streams tracks two
  branches. Do not reuse the older `51/54` or `52/54` ratios.
- The exact reviewed-SHA-to-head join remains outstanding. The WAFRN merge
  review and canonical SourceHut microblog.pub head remain explicitly open.
  Friendica add-ons also needs its official repository/branch identity
  reconciled before a head can be certified.
- The block-synchronization migration remains adopted into the current-patch
  workstream, with 69 focused private cases recorded as passing. It has not
  been run on a live database. Its migration guardian and supervisor controls
  remain owned by the separate migration operation and were not changed.
- No BE/FE runtime source, product changelog, build, test, deployment, or live
  database state changed in this review batch.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_RECENT_HEADS_183604Z.md -->
