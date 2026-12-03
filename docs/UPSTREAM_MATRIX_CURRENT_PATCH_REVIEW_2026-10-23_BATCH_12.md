# Current Matrix Patch Review, Batch 12

- Review date: 2026-10-23.
- This is the current-matrix task, separate from the legacy Native API/UI
  ledger. The canonical legacy reconciliation is 1,372 dispositioned / 40
  open / 1,412 total. Older dated matrix notes contain earlier snapshots and
  are not a current ledger count.
- Current-head baseline remains the 54-ref snapshot in
  `UPSTREAM_MATRIX_HEADS_20261023T023415Z_RESUME.csv`: 52 refs were refreshed,
  nine advanced, 43 were unchanged, and two were unresolved. The nine-ref
  delta contained 46 commits; the prior exact-SHA join found 15 receipts and
  31 without an exact receipt at that checkpoint.
- Batches 09-11 extend the patch-review receipts after that join. Their SHAs
  have not yet been fully joined against the 46-commit delta, so no updated
  global reviewed/open numerator is claimed. Batch 10's Discourse
  `995c593...` was already covered by Batch 08 and remains deduplicated.

## Misskey delivery-evidence repair

- Hollo's federation acceptance runner uses data already present in the
  receiver account rather than a URL lookup that can cause the receiver to
  fetch an otherwise undelivered object.
- The Misskey smoke harness previously used `ap/show` to resolve posts sent
  from Unfathomably. That can fetch on demand and could report success without
  proving ordinary inbound delivery.
- Changed `build_scripts/unfathomably-misskey-smoke.sh` to poll Misskey's
  authenticated home timeline (`notes/timeline`) and require an exact match on
  the ActivityPub `uri` for both the post and poll. This verifies arrival in
  the followed account's feed without performing a lookup fetch.
- Misskey documents the Home timeline as posts from followed users, and its
  API uses `notes/timeline` for that feed:
  <https://misskey-hub.net/en/docs/for-users/features/timeline/> and
  <https://github.com/misskey-dev/misskey/blob/develop/CONTRIBUTING.md>.
- This changes only isolated smoke-test evidence, not production behavior.
  The smoke test was not run in this batch; the change is unqualified.

## Reconciliation status

- Keep the legacy ledger and current patch-review queue as separate work items.
- Do not carry dated legacy row counts forward as the current ledger state.
- Next: join all current Batch 01-12 exact SHAs against the saved head delta,
  then continue with the earliest advanced commit lacking a patch disposition.
- No product changelog, test, build, lint, canonical FE change, deployment,
  or live-server operation occurred in this batch.
