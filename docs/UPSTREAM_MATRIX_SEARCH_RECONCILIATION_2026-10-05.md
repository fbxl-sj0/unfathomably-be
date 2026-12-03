<!-- Unfathomably peer audit: historical search reconciliation, not deployment proof. -->
# Historical search-index reconciliation

## Peer lesson and native gap

NeoDB commit `386c79a6812fa235d30ee8c22b6970f98cad3b6d` includes deleted
and merged records in index catch-up instead of only updating live records.
The previous native repair removes obsolete documents during new indexing
updates. It cannot find already-indexed documents whose objects disappeared
or became non-indexable without another update.

`SearchIndexCleanupWorker` checks one bounded page of existing index IDs each
minute. It uses the same native document eligibility rules as ordinary indexing,
and removes missing, private, opted-out and otherwise invalid documents. It
does not scan the complete objects table, rebuild the index or download media.

## Operation and recovery

- The worker runs only when Meilisearch is the configured search backend.
- The default page contains 200 IDs, with an absolute ceiling of 500.
- One small PostgreSQL checkpoint row records the offset and pending deletion.
- A transaction advisory lock prevents overlapping HA cleanup runs.
- No offset advance occurs while deletion is queued or processing.
- Confirmed deletion keeps the same offset because removal shifts later pages.
- Only the remembered deletion batch is rechecked for posts that became public.
- Missing pruned task receipts trigger the same bounded recovery instead of
  pinning the checkpoint indefinitely.
- Failed tasks and API errors remain errors; they are not reported as completed
  cleanup. Empty pages wrap the cursor back to zero.

Meilisearch does not order document listings by their primary keys. Concurrent
external changes can move page positions, so this is a repeated reconciliation
pass, not a claim of a globally consistent snapshot or serialization of every
index writer. It does not detect all missing valid documents or replace a
deliberate full initial index build.

The native index contains post documents, not NeoDB's independent catalogue
merge records and credited-person index. Those foreign schema dependencies
must not be invented in the native cleanup process.

## Configuration

```elixir
config :pleroma, Pleroma.Workers.Cron.SearchIndexCleanupWorker,
  enabled: true,
  batch_size: 200
```

Apply the checkpoint migration before running the worker. Operators with a
ConfigDB Oban crontab override must also include
`{"* * * * *", Pleroma.Workers.Cron.SearchIndexCleanupWorker}`.

The configured private search key needs document-read, document-delete,
document-update and task-read access. The worker uses the current document
fetch endpoint and falls back to the older GET endpoint only on 404/405, never
on authentication failures.

## References and qualification boundary

[NeoDB primary commit](https://github.com/neodb-social/neodb/commit/386c79a6812fa235d30ee8c22b6970f98cad3b6d),
[document fetch](https://www.meilisearch.com/docs/reference/api/documents/list-documents-with-post),
[batch deletion](https://www.meilisearch.com/docs/reference/api/documents/delete-documents-by-batch),
[task inspection](https://www.meilisearch.com/docs/reference/api/async-task-management/get-task).

Implementation is not consolidated qualification or live deployment. Isolated
regressions must cover bounds, pagination, deletion receipts, pending tasks,
API failures, HA exclusion and late visibility changes before promotion.

<!-- end of UPSTREAM_MATRIX_SEARCH_RECONCILIATION_2026-10-05.md -->
