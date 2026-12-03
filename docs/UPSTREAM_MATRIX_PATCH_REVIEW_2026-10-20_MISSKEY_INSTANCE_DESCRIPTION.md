# Misskey instance description commit disposition

PR #18013 (`76820f73954169dbe83d6875c095e2f46b50f476`, merged 2026-10-20)
converts the configured server introduction to plain text for generated link
preview HTML, removing markup and non-content blocks while preserving word
boundaries.

Unfathomably has no equivalent server-rendered instance-introduction link
preview. The nearest plain-text protocol outputs are NodeInfo `nodeDescription`
and the PWA manifest `description`. Both now pass through the existing
content-aware HTML-to-text helper, with a response regression covering a line
break and script payload. The Mastodon API's rich HTML description remains
unchanged for client compatibility.

Focused BE execution and release qualification remain pending.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MISSKEY_INSTANCE_DESCRIPTION.md -->
