# Upstream Matrix Patch Review 2026-10-23 Batch AJ

## Scope

Reviewed NeoDB commit [`386c79a6812fa235d30ee8c22b6970f98cad3b6d`](https://github.com/neodb-social/neodb/commit/386c79a6812fa235d30ee8c22b6970f98cad3b6d), `fix(catalog): remove deleted and merged items in idx-catchup, fix stale people docs`. The exact primary diff SHA256 recorded in the ledger is `6a07a4212ef8635ae8999f8147d60a5f610be808922a8e9b1569b802003b04b1`.

## Native owner comparison

The stale-document portion has a direct native owner. Current Meilisearch updates remove formerly public post documents when the source becomes private, invalid, empty, or opted out, and failed removals remain retryable. `SearchIndexCleanupWorker` also performs bounded cyclic ID reconciliation for historical Meilisearch post documents. It uses current native eligibility rules, persists asynchronous deletion receipts, preserves offsets when deletions shift later pages, restores documents that become eligible while deletion is pending, and yields when HA work already holds the lock.

NeoDB's additional merge and credited-person behavior has no native data owner. `Search.object_to_search_data/1` indexes public Note documents with their IDs and text fields. Unfathomably has no NeoDB-style merged-catalogue record or separately indexed credited-person document. Native book shelves and Worlds records are user-owned state, so applying NeoDB merge traversal to them would create unsupported ownership behavior.

The exact finite comparison is therefore complete: keep the native post-index repair and do not import foreign catalogue merge or people-index schemas. This does not claim full initial backfill, discovery of every missing eligible document, or serialization of all search writers.

## Current-source evidence

The following canonical files match the refreshed BE QA capture at `E:\codex-state\unfathomably-be-qa-refresh-20261023T080721Z-r5\source`:

- `lib/pleroma/workers/cron/search_index_cleanup_worker.ex`: `6E4E0572C646E6C38CEC2A6C3EC31D73E59DDA8A5DF4FF995E6C3E92F1B00EC8`
- `lib/pleroma/search/index_cleanup_state.ex`: `E4451400A2A57EDFD70FC6EC4DD38EC408471F9D9CC3BC77C191051FBC53D662`
- `lib/pleroma/search/meilisearch.ex`: `6286CAC515CC563ADAA4252B34C9DB19E319B99D3B01D178706FB8255FE0E588`
- `lib/pleroma/workers/search_indexing_worker.ex`: `AF9C29EECE9282E4A011112C6D965BAB53F2C35C4F6FD56ACE6B3E69A51F312D`
- `test/pleroma/workers/cron/search_index_cleanup_worker_test.exs`: `F4022D04F8014D0AF41E5555B77C5B9E8B1512939598F4AD3EF35E5000455720`
- `test/pleroma/search/meilisearch_lifecycle_test.exs`: `085BA1D02F6A54EE4F9E0E41002BE12D54229B47E2F5E0BE96CBBA5E9933B554`

The earlier focused worker qualification recorded 45 checkpoint and API/task regressions passing. The follow-on source note records 59 restoration cases and a later 71-case indexing-retry scope; those cohorts overlap and are not additive. The tests use a mocked search API and do not claim a live Meilisearch-server test.

The current refreshed full BE run passed 12,604 of 12,623 tests, failed 19, and excluded 107. It used OTP 29.0 while the project pins OTP 29.1.1. No candidate-specific rerun was made here. The overall BE release gate remains open. A prior delivery note records the native search repair in release `uf-native801-indexing-retry-20261012` on B then A; the current task's final release and live state still require fresh verification.

`CHANGELOG.md` already records the native search repair. The requested consolidated changelog synchronization, including the canonical `changelog.txt`, remains a final release task. No application source, test, or live node changed in this review.

## Disposition

Updated the exact row to `native_search_reconciliation_implemented_foreign_catalogue_dependencies_no_native_owner_closed`. The native post-index behavior is already implemented; NeoDB's merged catalogue and credited-person index do not have native counterparts.