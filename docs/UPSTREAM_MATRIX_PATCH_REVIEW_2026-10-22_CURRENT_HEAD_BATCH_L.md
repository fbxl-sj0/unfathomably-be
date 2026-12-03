# Upstream Matrix Patch Review: Current-Head Batch L

Date: 2026-10-22
Scope: The three exact current-head commits that had no SHA-matched disposition in the patch-review documents during the current-head reconciliation. This closes only these three review items; it does not close the wider matrix audit.

## Lemmy: blocking an administrator

Commit: `LemmyNet/lemmy@f462da567f1555d76ef0055617f96b5d061a6b3e` (`Allow a user to block an admin. (#6711)`)

Upstream patch: https://github.com/LemmyNet/lemmy/commit/f462da567f1555d76ef0055617f96b5d061a6b3e.patch

The patch removes a special-case refusal when a user blocks an administrator. The local account-block path delegates to the ordinary relationship operation and has no administrator-role prohibition. The behavior is already compatible, so there is no code change to port.

## Mastodon: remove the discovery preference

Commit: `mastodon/mastodon@a8b8d3780e8df3861cb57abad9c1ac2b12a81834` (`Remove discovery area in settings (#41258)`)

Upstream patch: https://github.com/mastodon/mastodon/commit/a8b8d3780e8df3861cb57abad9c1ac2b12a81834.patch

The patch removes the per-user trends/discovery control from Mastodon's appearance settings; it does not change discovery APIs or federation. Exact preference identifiers (`setting_trends`, `show_trends`, and `web.trends`) are absent from the local FE and BE sources. The FE does have separate, workflow-oriented discovery features, not a matching preference to remove. No code change is appropriate.

## WordPress ActivityPub: capability-aware block user selection

Commit: `Automattic/wordpress-activitypub@3d57ac172d85678b446123b2ea6f546f0cceaf93` (`Fix the user selection in blocks when a user can't be edited (#3934)`)

Upstream patch: https://github.com/Automattic/wordpress-activitypub/commit/3d57ac172d85678b446123b2ea6f546f0cceaf93.patch

The patch makes the WordPress ActivityPub Gutenberg account picker request users with the plugin capability and view context, so accounts the editor cannot modify are not incorrectly omitted from block configuration. This is specific to WordPress REST capabilities and its Gutenberg block editor. Unfathomably does not expose that editor or a corresponding WordPress-account block picker, so there is no compatible local code path to change.

## Result

Three exact current-head patches reviewed and dispositioned; zero product-code changes warranted. No tests or deployment were performed because behavior is unchanged. Continue the remaining matrix review from the canonical current-head inventory; do not count this small batch as completion of the full audit.