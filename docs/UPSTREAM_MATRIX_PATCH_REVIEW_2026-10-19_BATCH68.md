# Upstream matrix patch review: batch 68

Date: 2026-10-19

## WordPress ActivityPub

Reviewed commit `6e1a605267cfd108d68dc2f8714668386dd3f234`,
"Anchor the well-known rewrite rules" (2026-10-18), from the official
`Automattic/wordpress-activitypub` repository.

The patch has three runtime behavior areas:

- `includes/class-router.php` anchors the WebFinger, NodeInfo, and OAuth
  authorization-server rewrite expressions and permits only an optional final
  slash. This prevents a WordPress plugin from claiming a path-suffixed
  well-known URL owned by another plugin.
- `includes/functions-post.php` builds generated summaries through WordPress
  `get_the_excerpt` filters, preserves the prior global post while those
  filters run, and keeps selected wrapper-block text in the result.
- `includes/class-mention.php` leaves full `@user@host` text intact while
  WordPress is building an excerpt, so tag stripping does not erase the
  mention's host before ActivityPub linking runs.

The Podlove integration change is comment-only; the other changed files add
changelog entries and regression tests. The first area does not map directly:
canonical Unfathomably registers static Phoenix route segments for its
well-known endpoints, not WordPress prefix rewrite expressions shared among
plugins. The excerpt and mention behavior depends on WordPress content filters,
global post state, and Podlove's summary field; no equivalent local hook or
defect was established. No BE or FE product change is justified by this
commit.

Primary source: [WordPress ActivityPub commit
6e1a605](https://github.com/Automattic/wordpress-activitypub/commit/6e1a605267cfd108d68dc2f8714668386dd3f234).

No tests, build, or deployment were run because no runtime source changed.
