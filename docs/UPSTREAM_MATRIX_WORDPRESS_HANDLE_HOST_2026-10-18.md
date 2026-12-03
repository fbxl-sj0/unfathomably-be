# WordPress ActivityPub handle-host review - 2026-10-18

WordPress ActivityPub commit
[`901b67e`](https://github.com/Automattic/wordpress-activitypub/commit/901b67e0444f260333205d8e916f2d4941082536)
trims a path, query, or fragment from the host portion of an `acct:` handle so
domain policy uses the actual authority. The plugin's latest
[`6e1a605`](https://github.com/Automattic/wordpress-activitypub/commit/6e1a605267cfd108d68dc2f8714668386dd3f234)
also anchors `.well-known` rewrites, avoiding collisions with longer paths
owned by other discovery plugins.

Unfathomably's WebFinger resolver already validates the derived authority
strictly, but treated the entire `user@host/path` suffix as a host and rejected
the lookup. Host extraction now removes only the suffix when selecting the
network destination; the complete account resource remains encoded in the
WebFinger request and response validation. This preserves the existing strict
scheme, userinfo, port, query, and fragment checks on the actual authority.

The WordPress rewrite change is not a direct match to the host-normalization
repair. The inspected local router declares WebFinger as an explicit
`GET /.well-known/webfinger` route; this review does not establish behavior for
all well-known endpoints. This focused source change is unqualified; no test,
build, or deployment was performed.
