# Current Matrix Patch Review, 2026-10-23, Batch BS

## Reconciliation

- This receipt advances the current-matrix patch review only. The 1,412-row
  historical ledger remains a separate task at 1,403 dispositions and 9
  open revalidations; no historical row changed.
- The canonical current-matrix review was at 51/54 platform references after
  Batch BR, with Iceshrimp JS, WAFRN, and microblog.pub still open. This review
  closes the microblog.pub reference, bringing the current-matrix count to
  52/54. Iceshrimp JS and WAFRN remain open.

## microblog.pub

- Verified the official SourceHut refs page reports `v2` as the default branch
  and points its tip to `9c8693ea555d6363c8e56798df640489fa6b4f44`.
- Reviewed the exact tip patch, `Quick hotfix for retries` (2023-07-14). It
  changes the incoming and outgoing retry-exhaustion checks from equality with
  `_MAX_RETRIES` to `tries >= _MAX_RETRIES`, so an activity already beyond the
  retry limit is still marked terminal instead of being scheduled again.
- Unfathomably's corresponding bounded retry paths already compare attempts
  with `>=` limits in the remote-fetch, inbox-receiver, and janitor cleanup
  workers. The patch's correctness lesson is already implemented; no duplicate
  source change or changelog entry is appropriate.
- Disposition: exact current-head patch reviewed; no-port because the equivalent
  retry-boundary protection is already present locally.

## Sources

- Official default-branch and refs page:
  https://git.sr.ht/~tsileo/microblog.pub/refs
- Official current branch log:
  https://git.sr.ht/~tsileo/microblog.pub/log
- Exact reviewed patch:
  https://git.sr.ht/~tsileo/microblog.pub/commit/9c8693ea555d6363c8e56798df640489fa6b4f44.patch

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_BATCH_BS.md -->
