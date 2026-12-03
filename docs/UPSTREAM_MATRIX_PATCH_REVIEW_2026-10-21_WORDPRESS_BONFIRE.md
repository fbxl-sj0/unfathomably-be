# Exact-Head Patch Review: WordPress ActivityPub and Bonfire

Review date: 2026-10-21

This receipt covers the exact official heads checked in this pass. It does not
change the historical commit ledger or claim overall matrix completion.

## WordPress ActivityPub

- Commit: `2a33276649075281711ba992a3d1990952fa0555`.
- The patch lets the WordPress Gutenberg reactions block use the active theme's
  link color and hover underline in its editor preview. It changes block color
  support and the preview element from a span to a non-navigating anchor; it
  does not change ActivityPub output or federation behavior.
- No BE or FE patch is indicated. Our FE has no Gutenberg block editor to which
  this editor-specific behavior could apply.

Primary source:
https://github.com/Automattic/wordpress-activitypub/commit/2a33276649075281711ba992a3d1990952fa0555

## Bonfire

- Commit: `83910578d155566bd6f57689cbe4c0bd0b29ae9b`.
- The head updates seven localization catalogs. It changes no executable
  federation behavior. The added translator context URLs point to examples
  involving a failed quote request and remote-group synchronization; these are
  useful operational examples, not code changes in this commit.
- The FE's remote group preview already exposes loading and unavailable states
  in `src/features/group/group-preview-items.tsx`. The successful-empty result
  path still needs a focused UX decision: distinguish a genuinely empty remote
  outbox from content that has not yet reached this server, without promising
  that backfill is guaranteed. No copy change is selected from a localization
  context line alone.
- No BE or FE patch is indicated by this commit itself.

Primary source:
https://github.com/bonfire-networks/bonfire-app/commit/83910578d155566bd6f57689cbe4c0bd0b29ae9b

## Follow-up

Inspect the remote-group preview's successful-empty response contract before
adding a synchronization hint. Continue reviewing remaining matrix heads by
exact SHA; head lookup completion and patch-review completion remain separate
measures.
