# WordPress ActivityPub: seven-day commit review

Repository: `Automattic/wordpress-activitypub` (`trunk`)

Window: 2026-10-16 18:36:04 UTC through 2026-10-23 18:36:04 UTC

The primary GitHub commits API returned 22 commits for this exact interval.
The latest commit in the window is `7dc8a6d66f83b599f9e37922071c914a6c735509`.
All 22 subjects were screened; seven behavior-bearing diffs were examined.
No runtime behavior defect was found. A supplementary BE validation test was
added for underscore preservation on incoming ActivityPub hashtag names; no
runtime source or FE behavior changed, so no product changelog entry is due.

## Behavior review

- `efd675fe9744cbdb301f1bbe913a3e4591df5ca8` keeps underscores in hashtags.
  Unfathomably already preserves underscore tags in `Pleroma.Formatter`; the
  formatter regression test includes `#fact_3`. The additional
  `TagValidator` regression asserts that `veranda_vestli` remains unchanged at
  the inbound ActivityPub validation boundary.
- `fb01bca0fc851b17468b9b38f3df7836557b2765` binds quote and feature request
  responses to the actor that owns the requested object. `Pleroma.InboxRecipient`
  already enforces the FeatureRequest target and QuoteRequest target author's
  identity, including shared-inbox handling and verified-document retries.
  `inbox_recipient_target_test.exs` covers those cases. No patch needed.
- `aa65a64a683a4b97899fdf110d9d92d7ab16f099` skips unusable remote attachments
  instead of losing the post, normalizes media forms, restricts URLs to HTTP(S),
  and bounds candidate processing. The BE already filters unsafe URL candidates,
  caps URL candidates, and drops malformed attachment fields while retaining a
  valid post. Existing attachment and Article/Note validator tests cover this
  behavior. No patch needed.
- `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1` builds WordPress post summaries
  from filtered excerpts so content hidden by site plugins is not reintroduced
  into ActivityPub summaries. This is coupled to WordPress excerpt and block
  filters; no equivalent auto-excerpt path was identified for Unfathomably, so
  no direct port was selected.
- `64be4face5610b4535f4eb38fe0536779af85182` hides replies to remote posts from
  WordPress comment feeds and widgets. Unfathomably does not expose the
  WordPress comments-feed surface; this is not a backend federation change.
- `6e1a605267cfd108d68dc2f8714668386dd3f234` anchors WordPress rewrite regexes
  for `.well-known` paths. Unfathomably declares exact Phoenix routes for
  WebFinger and NodeInfo rather than prefix rewrite rules, so the same
  suffix-capture defect is not present.
- `ff52d8db8dab4c2227b4b031ed0375f5e4073999` adds placeholders and shared-grid
  sizing to the WordPress reactions block when an action is unavailable. This
  is Gutenberg block layout behavior, not a protocol or Unfathomably FE
  interaction contract; no port selected.

## Remaining screened commits

These commits were screened by subject and classified as WordPress block/editor
presentation, administration UI, dependency, or CI-tooling changes. Their
surfaces are not used by Unfathomably and no dependency was changed:

- `7dc8a6d66f83b599f9e37922071c914a6c735509` reaction buttons inherit theme font.
- `3d57ac172d85678b446123b2ea6f546f0cceaf93` fixes WordPress block user selection.
- `b45fdd3ba41e34baede748e84d541d2cd80010f0` updates the WordPress Babel preset.
- `2a33276649075281711ba992a3d1990952fa0555` applies theme link color to reaction counts.
- `a2202f4e4dbcf1edf01e651d66c65dde8b089faa` adds reaction-block spacing controls.
- `0804329b42674988af3ec0a924b452cc556b385a` adds a reaction-count display style.
- `4fd6e735e6c7d9ccac03573d391a9056d48abdab` updates markdown-it.
- `2604c2c0a10458abe392d03e32d606da9f56c6e9` updates launch-editor.
- `34f8eb83bdd61a04a0d666c45dae4c8cacbd260c` updates @base-ui/react.
- `12e0206e3326047c59eff633d1620e1743a7bc26` updates @wordpress/env.
- `f7e0235c2cabb5840aa5a5a9994e50c4680af4d7` updates follow-redirects in the plugin.
- `eb1cc7cdf0f3f6ad46586260e2fb94f19cf882e5` updates @wordpress/icons.
- `7c354a0c575d38013bbbd124a741b01e77976b54` updates Playwright tests.
- `d248130236a049ff8abdbdb977b5668d401c0ade` updates Testing Library user-event.
- `0a76e3c35301c4022aa62a569d832b8f45edcb6b` updates the CodeQL GitHub Action.

A supplementary BE validator regression test was added but not run in this
continuation. The existing formatter regression was inspected; this is not a
claim that either focused test or the full suite passed. No FE build, source
synchronization, or live deployment was performed.

<!-- end of WordPress ActivityPub seven-day commit review -->
