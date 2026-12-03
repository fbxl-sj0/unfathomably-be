# Pixelfed pinned-status visibility follow-up

Review date: 2026-10-24

## Upstream change

Pixelfed PR [#7457](https://github.com/pixelfed/pixelfed/pull/7457), merged as
commit [`0be36f758f5df7662c586783af39801e9a65fa0e`](https://github.com/pixelfed/pixelfed/commit/0be36f758f5df7662c586783af39801e9a65fa0e), adds the viewer's allowed visibility scopes to the pinned-only branch of `accountStatuses`. Its regression test covers a private pinned post with media: anonymous and non-follower viewers must not receive it, while the author still sees it and a public pinned post remains visible anonymously.

This is a privacy boundary, not merely a profile rendering detail. The vulnerable shape is a special pinned-results query that bypasses the visibility filter used by the ordinary paginated status query. The pinned query must preserve the same per-viewer visibility contract, including when media-only filtering is requested.

## Unfathomably disposition

The existing local audit receipt did not establish parity for account-pinned
status results, and separately left the hidden-object behavior of group pinned
collections unresolved. Those are distinct surfaces: Pixelfed's patch does not
prove a defect in Unfathomably's ActivityPub group collection, nor does group
collection handling prove the Mastodon-compatible account endpoint is safe.

Disposition: `verification_required`; no source change is claimed in this
receipt. On the next source-review pass, inspect the account pinned-status
query and group featured/pinned collection independently. Add viewer-matrix
regressions for author, authorized follower, unauthorized follower, and
anonymous access according to the status visibility rules, and assert that
filtered results expose neither the status nor its media metadata. Do not copy
Pixelfed's scope list blindly; use Unfathomably's own visibility policy and
authorized-fetch behavior.

The current-head CSV was not modified. This follow-up does not alter its
47/53 receipt-join checkpoint or the separate 1,412/0 legacy-ledger state.

No source files, changelogs, builds, tests, or deployments were changed by this
review.

## 2026-10-27 local Group pin follow-up

The group timeline renderer already checks both the activity envelope and its
cached object against the requesting viewer before preparing media metadata.
The pinned timeline still built its pagination links from the unfiltered
candidate page, which could disclose a hidden pin's activity ID. The pinned
route now derives cursor entries using the same cached activity/object
visibility check.

Added a controller regression matrix for the author, an accepted follower, an
unrelated signed-in reader, and an anonymous reader. It checks the hidden
status and attachment metadata, plus cursor IDs. Added a separate Group-actor
featured-collection regression to keep private pin media out of the public
ActivityPub collection.

The focused ExUnit tests were not run in this Windows checkout because the
native `majic` dependency requires `arpa/inet.h`. No build, CSV/ledger
disposition, frontend change, or deployment was made. This follow-up records
local source/test work only; runtime qualification remains separate.
