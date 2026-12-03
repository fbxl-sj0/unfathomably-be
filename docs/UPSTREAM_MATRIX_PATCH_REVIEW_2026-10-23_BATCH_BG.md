# Upstream patch review - Batch BG

Date: 2026-10-23
Scope: Mastodon current-head commit `559688e153ce3a50b26e327bfe488743da99f3dc`.

## Upstream behavior

The migration adds `action_category` to Mastodon's account warning presets with
the default `all_actions` and `NOT NULL`. That database default also populates
existing rows, so the explicit null-only update is redundant. The request spec
now expects a successful redirect when the field is omitted.

Primary source: [Mastodon commit 559688e](https://github.com/mastodon/mastodon/commit/559688e153ce3a50b26e327bfe488743da99f3dc),
[complete diff](https://github.com/mastodon/mastodon/commit/559688e153ce3a50b26e327bfe488743da99f3dc.diff).

## Native surface comparison

The canonical BE search across `lib`, `priv`, and `test` found no account
warning-preset model, `action_category` field, or equivalent moderation-preset
workflow. The FE source search likewise found no corresponding preset UI or
field. The migration behavior is sound for Mastodon's schema but has no native
Unfathomably target; introducing a parallel moderation-preset subsystem just
to mirror this peer migration would add unrelated product surface.

Disposition: no direct port; no source or changelog change warranted.

## Qualification

The official commit and full diff were reviewed. The scoped BE and FE searches
returned no matches. No code changed and no tests were run for this no-port
assessment.

<!-- end of Batch BG -->
