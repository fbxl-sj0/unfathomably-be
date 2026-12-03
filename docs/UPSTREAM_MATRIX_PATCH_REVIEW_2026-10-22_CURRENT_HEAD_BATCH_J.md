# Upstream Matrix Patch Review: Current Heads, Batch J

## Hollo

- Reviewed `fedify-dev/hollo` head `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081`
  (2026-10-17) and security fix `25bb64cb4b1dc37b4928f63b18b284f2c43eb477`
  for GHSA-v2qh-w789-xxj6.
- The upstream bug allowed a token with `write:statuses` to delete another
  account's or cached remote status by UUID, and disclose its rendered content.
  Unfathomably already authorizes deletion in `CommonAPI.delete/2` before the
  controller renders the retained pre-delete activity. Ordinary users must be
  the object's actor; configured moderators/admins retain the intentional
  moderation path. Existing tests cover non-owner local deletion and that
  moderation behavior.
- Added API regression coverage asserting that a normal `write:statuses` token
  receives the existing 404 for a cached remote status and that the Activity
  remains present. This is test-only hardening; no production behavior changed.
- Reviewed Hollo's remote language preservation fix from issues #647/#659.
  Unfathomably already normalizes `contentMap`, derives language from the
  content-map value matching the plain `content`, and has incoming regression
  cases for language detection and content-map handling. No equivalent defect
  was found.
- Hollo's 0.9.23 Fedify security dependency upgrades (GHSA-4qhx-hhwf-8685 and
  GHSA-8863-8468-7hq7) are not directly portable as a dependency change because
  Unfathomably does not use Fedify. They remain candidates for separate
  protocol-level comparison against Unfathomably's own actor-origin and key
  ownership validation, rather than assuming library behavior maps directly.

## Qualification

- Regression added; not run in this audit slice.
- No FE, dependency, runtime, database, or deployment change made.
- The 52-project matrix audit remains in progress; this note records one
  current-head review and does not revise an aggregate completion count.
