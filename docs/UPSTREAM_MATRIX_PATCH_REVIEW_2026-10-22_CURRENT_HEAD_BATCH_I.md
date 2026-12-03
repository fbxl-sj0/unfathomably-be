# Upstream matrix patch review: current heads, batch I

Date: 2026-10-22

## Reviewed current heads and dispositions

- Forgejo `b021976fb1a87ec18543c3a5586ecfabcc1c06e7` raises its Node engine
  requirement to 22.18 because its build now relies on native TypeScript
  execution. This is specific to Forgejo's frontend/build pipeline and does
  not establish a runtime requirement for Unfathomably.
  Source: https://codeberg.org/forgejo/forgejo/commit/b021976fb1a87ec18543c3a5586ecfabcc1c06e7
- Mobilizon `f2590486f6ee056f01fa05412a16f9a08c65357e` prepares release
  5.2.5-RC1 by changing version metadata and matching snapshots only.
  Source: https://framagit.org/kaihuri/mobilizon/-/commit/f2590486f6ee056f01fa05412a16f9a08c65357e
- AT Protocol `790c3b652b537f0af953379883e25981d9bca624` publishes package
  versions for the Undici security update. The underlying change pins patched
  Undici versions in `@atproto-labs/fetch-node` (the Node SSRF-safe fetch
  package). Unfathomably does not use that Node package, so no dependency
  change applies.
  Source: https://github.com/bluesky-social/atproto/commit/790c3b652b537f0af953379883e25981d9bca624
- Bluesky web app `74bdcbe211f28fbd6a443579bcdfcb721e061e6e` updates CI
  certificate handling on runner images. This is not an application runtime
  change.
  Source: https://github.com/bluesky-social/social-app/commit/74bdcbe211f28fbd6a443579bcdfcb721e061e6e
- Mastodon `559688e153ce3a50b26e327bfe488743da99f3dc` completes a
  warning-preset migration by making `action_category` non-null with an
  `all_actions` default. The setting is Mastodon-admin-specific and no
  corresponding schema defect was identified here.
  Source: https://github.com/mastodon/mastodon/commit/559688e153ce3a50b26e327bfe488743da99f3dc
- Pleroma `256c493ec6935ccc9994d4c3b1126cba779bce12` removes legacy
  PostgreSQL sequences after activities, chats, and users were converted to
  Flake IDs. Unfathomably still relies on integer-backed database IDs, so
  dropping these sequences would be unsafe and is not applicable.
  Source: https://git.pleroma.social/pleroma/pleroma/commit/256c493ec6935ccc9994d4c3b1126cba779bce12
- Wanderer v0.21.1 adds nightly search-index reconciliation. Unfathomably
  already has a bounded `SearchIndexCleanupWorker` that checks indexed
  documents against current objects, repairs mismatches, and removes obsolete
  documents; the reliability pattern is already present.

## Remaining comparisons

- GoToSocial's punycode-aware full-URI host invariant still needs direct
  comparison with local validator coverage before deciding whether to extend
  validation.
- Friendica's uncached PeerTube contact fetch still needs a direct comparison
  with the local remote-actor follow workflow.
- This batch made no code, dependency, test, or deployment changes.
