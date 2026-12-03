# Mastodon patch review: remote feed media filter

- Repository: `mastodon/mastodon`
- Commit: `a7e88534b8b392029730670f4374155bfeb855ff`
- Subject: Fix "Media only" toggle missing in Fediverse Feeds column header
- Upstream time: 2026-10-21 13:17:30 UTC
- Disposition: applicable; adapted in Unfathomably FE.

The upstream patch restores a visible media-only setting in the redesigned
Fediverse live-feed header. Unfathomably already applied the saved
`remote.other.onlyMedia` value to remote timeline pagination and WebSocket
filtering, but the remote-instance timeline rendered no control to change it.

The FE now exposes an accessible `Media only` button on pinned and unpinned
remote-instance timelines and dispatches the existing persisted setting action.
The behavior matches the existing public timeline filter without adding a new
backend API or filter implementation.

Focused lint qualification is pending. No backend runtime behavior or
production deployment is included in this review.
