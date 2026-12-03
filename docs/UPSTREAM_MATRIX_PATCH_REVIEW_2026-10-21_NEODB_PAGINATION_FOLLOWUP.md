# NeoDB Pagination Follow-up

Review date: 2026-10-21

Upstream commit `7c834971285b2cd243ae68ef6ccda018e267289b` changes NeoDB's
custom paginator to calculate page counts from the requested page size rather
than its configured default. Comparing that behavior with the local remote
catalogue adapter exposed a related offset bug: requests sent `limit` as
`page_size`, but derived `page` from a fixed size of 16. A page request with
`limit=12` and `offset=12` therefore repeated page 1.

The BE now derives the remote page number from the same requested `limit` it
sends as `page_size`. A focused regression test asserts the generated request
uses `page=2&page_size=12`.

Qualification attempt:

- `mix test test/pleroma/web/activity_pub/native_discovery_test.exs` was run
  from a temporary drive alias to avoid Make misparsing the workspace path.
- The run stopped before project compilation because the `:majic` dependency
  requires Unix `arpa/inet.h`, which is unavailable in this Windows toolchain.
- Result: not qualified, not deployed. Do not count the test as passed.

Primary source:
https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b
