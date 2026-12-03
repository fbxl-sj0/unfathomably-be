# GoToSocial author search operator reconciliation

GoToSocial documents `from:username` and `from:username@domain` as status
search operators. The 2026-10-20 continuation receipt marked this as the only
remaining partial product candidate in its recent GoToSocial slice.

The current Unfathomably source already implements the behavior:

- `Pleroma.Search.parse_status_query/1` recognizes standalone, unquoted
  `from:` tokens and keeps quoted operator-like text literal.
- PostgreSQL search resolves the author handle and applies it before offset
  pagination. Unknown or conflicting author filters return no results.
- Meilisearch routes `from:` searches through PostgreSQL, so the author filter
  applies before pagination rather than being lost after index paging.
- Existing focused tests cover parsing, a known author, conflicting author
  filters, and an unknown remote handle.

The API operation schema did not document the supported operator. Both v1 and
v2 search descriptions now include local and federated handle forms. No runtime
search behavior was duplicated or changed. The focused BE test file was not
executed in this pass, so runtime qualification remains unverified here.

Primary behavior reference: https://docs.gotosocial.org/en/latest/user_guide/search/
