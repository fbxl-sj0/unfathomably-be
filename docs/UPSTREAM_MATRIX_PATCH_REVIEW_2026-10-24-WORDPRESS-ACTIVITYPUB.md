# WordPress ActivityPub matrix review: 2026-10-24

This note records a focused review of recent changes in
`Automattic/wordpress-activitypub`. It does not close the broader matrix lane.

## Findings

- `aa65a64a683a` skips unusable remote attachments. Unfathomably already
  normalizes optional attachment shapes, bounds scanning to 100 candidates,
  rejects unsafe credential-bearing URLs, and isolates malformed attachments
  without discarding valid media. It intentionally supports audio, video, and
  documents as well as images, so WordPress's image-specific behavior should
  not be copied. See `lib/pleroma/web/activity_pub/transmogrifier.ex` and
  `test/pleroma/optional_attachment_isolation_test.exs`.
- `efd675fe9744` preserves underscores in hashtags. Existing local formatting
  covers `#fact_3`, and ActivityPub tag validation covers a WordPress-style
  `veranda_vestli` tag. No port is needed.
- `fb01bca0fc85` and `b9ba47b1b029` bind quote/feature consent responses to the
  addressed actor and prove ownership of the requested collection. The local
  inbox-recipient tests already reject a FeatureRequest processed for the wrong
  actor, while preserving its shared-inbox behavior. Feature authorization
  additionally requires the fetched collection ID to equal the requested URI
  and its sole attributed actor to equal the requester. Quote-request validation
  checks canonical object identity and attribution. No matching defect was
  found.
- `64be4face561` removes replies to remote WordPress posts from WordPress's
  comments feed and comments widgets. That is a WordPress comments-query
  behavior, not an ActivityPub delivery rule; it has no direct equivalent in
  the source-item endpoint reviewed here.
- `dc3aa666763d` aligns WordPress's generated excerpt with filtered content,
  the `<!--more-->` marker, and Details-block titles. This is local WordPress
  excerpt generation, not a wire-format change. A separate longform rendering
  audit would be needed before proposing a port.
- `1092ffbf5538` improves internationalized WebFinger handles. Unfathomably's
  local WebFinger path already accepts Unicode and percent-encoded nicknames
  and matches Unicode and ASCII domain forms; local formatter tests also cover
  Unicode handles. The reviewed tests do not establish complete RFC 7565
  canonical `acct:` serialization for a Unicode username and IDN host across
  both discovery directions. Keep that comparison open rather than claiming
  full parity.

No production code, tests, release changelog, or deployment was changed during
this review. The open IDN serialization comparison is the actionable next
check for this platform.

# end of review
