# NeoDB source-window disposition

Reviewed source window: 2026-10-12 through 2026-10-19, through the head recorded
in `UPSTREAM_MATRIX_SOURCE_REFRESH_2026-10-19_BATCH5.md`.

## Peer changes

- NeoDB's signed actor-refresh change uses its signed GET helper during account
  migration. Unfathomably's actor refresh already uses the bounded,
  origin-validated ActivityPub document fetch path, with signed object fetches
  enabled by default. No additional behavior change was justified.
- NeoDB's malformed podcast `last` cursor fallback is specific to its episode
  listing. Unfathomably's `last` discovery reference is bounded to HTTP(S), and
  API timeline cursors use typed validation. No matching defect was found.
- The remaining source-window changes are type-checking, lint, dependency, and
  translation maintenance without a direct BE/FE behavior equivalent.

## Separate local UI improvement

The bulk mark-as-read control recorded in the FE changelog is an independent
Unfathomably usability improvement, not a NeoDB backport. The BE already exposes
`POST /api/v1/conversations/read`; the FE now uses it, updates local unread state
only after success, prevents duplicate requests while pending, and displays a
retryable error on failure. No BE route or database change was needed.

## Qualification and deployment

The FE change is source-only and is not yet test-qualified or deployed. No live
service or database was modified during this review.
