# Ghost ActivityPub delete-failure response review - 2026-10-24

## Upstream change

Repository: https://github.com/TryGhost/ActivityPub
Commit: `ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3` (2026-10-20)

`PostController.handleDeletePost` previously returned `JSON.stringify(err)` in
an HTTP 500 response after logging the deletion failure. The commit retains the
500 and server-side error log, but returns an empty body. Its unit test covers
a related-activity-store failure and asserts the empty response.

## Local comparison

The closest public endpoint is `DELETE /api/v1/statuses/:id` in
`Pleroma.Web.MastodonAPI.StatusController`. Existing tests assert the normal
Mastodon error response for missing, unauthorized, and remote statuses. Ghost's
handler is an internal post-service API, not an ActivityPub Delete inbox
response, so copying its status/body contract would not improve federation
interoperability. No matching exception-serialization path was established in
the reviewed local status-delete surface.

## Disposition

The exact local status-delete endpoint does not serialize exception objects,
so Ghost's response-body change was not copied there. Following the same
server-log/client-response boundary through the admin MediaProxy purge path
did uncover an adjacent defect: the endpoint discarded a failed invalidation
result and still returned success, while the script adapter returned inspected
internal error text to its caller.

That path now keeps detailed adapter diagnostics in server logs, returns a
stable error from the adapter, maps failed or unexpected provider results to a
generic HTTP 503, and only bans URLs after invalidation succeeds. The API
schema and regression tests cover the failure response and ensure provider
details are not returned to the admin client. This is a concrete local repair
inspired by the commit's error-boundary principle, not a direct Ghost patch.

This is one scoped commit review, not a complete audit of the Ghost ActivityPub
repository or the 53-ref current-head corpus. Regression tests were added but
not run in this pass; no build or deployment was performed.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_GHOST_ACTIVITYPUB_DELETE_FAILURE.md -->
