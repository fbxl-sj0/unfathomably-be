# Current matrix-head patch review, 2026-10-23, Batch 09

This batch continues the current-head review lane. It is separate from the
legacy 1,412-row API/UI ledger and does not alter that ledger's counts.

## Reconciliation

- The legacy ledger already reconciles Batch AF's Gancio key-URL disposition
  at 1,372 dispositioned, 40 open, 1,412 total.
- The current-head baseline remains the captured 46-commit delta described in
  Batch 08. Its earlier exact-SHA join found 15 matching receipts and 31 without
  a receipt. The timestamp-filtered GitHub API query for 2026-10-23 02:34:15Z
  through 13:39:00Z returned 40 commit records; this is not the same query as
  the saved SHA-ancestry delta, so it must not replace the 46-commit baseline.
- This batch records two additional patch-level reviews. Their overlap with the
  prior 15/31 split has not been joined by SHA, so no global remaining count is
  changed here.

## Reviewed patches

### Misskey room invitation block enforcement

- Commit: `3e01e6ed2eb0f8726216caa62f8c4e81dee2ea35`
- Primary patch: <https://github.com/misskey-dev/misskey/commit/3e01e6ed2eb0f8726216caa62f8c4e81dee2ea35.patch>
- Misskey checks blocks in both directions before creating a chat-room invite
  and removes pending room invitations in both directions when a block is
  created.
- Disposition: no direct federation change selected. The patch concerns
  Misskey's private chat-room invitation state, not an ActivityPub wire
  operation or a common federated group-membership contract. No equivalent
  cross-platform behavior should be inferred from this commit alone.

### WordPress ActivityPub hashtag underscores

- Commit: `efd675fe9744cbdb301f1bbe913a3e4591df5ca8`
- Primary patch: <https://github.com/Automattic/wordpress-activitypub/commit/efd675fe9744cbdb301f1bbe913a3e4591df5ca8.patch>
- The WordPress plugin's hashtag escaping now preserves underscores rather
  than converting them into camel-cased word separators.
- Disposition: already supported locally; the backend formatter regression
  coverage includes an underscore-bearing hashtag such as `fact_3` and expects
  the underscore to remain in the linked tag. No source change is justified by
  this patch.

## Qualification and deployment

- No product source or changelog was changed in this batch.
- No tests, build, or deployment were run; both findings are source-level
  dispositions against existing behavior or a separate product workflow.
- The current-head matrix review remains open. Resume from the captured exact
  SHA delta, reconcile each candidate against receipts by full SHA, and keep
  legacy API/UI ledger counts separate.
