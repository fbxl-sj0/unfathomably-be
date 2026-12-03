# WordPress ActivityPub reaction-count block review

## Upstream patch

- Repository: `Automattic/wordpress-activitypub`
- Commit: `0804329b42674988af3ec0a924b452cc556b385a`
- Date: 2026-10-21
- Subject: Add a Counts style to the Reactions block

The patch adds a block style that renders comment and reaction totals as a
small row of links, adds a label toggle, and applies the WordPress avatar
setting to an explicitly selected facepile. It updates the PHP server renderer,
block metadata, editor preview, styles, generated assets, and PHP tests.

## Local disposition

No code port is warranted. This is specific to WordPress block-editor and
server-rendered block presentation, not an ActivityPub wire-protocol change.
Unfathomably's status cards already render the corresponding reply and reaction
counts beside native post interactions; adding a second WordPress-shaped
presentation would duplicate existing behavior rather than improve federation
or the current user workflow.

This commit is now fully patch-reviewed and dispositioned. No local test or
changelog change is needed for a no-port review.

## Source

- [Upstream commit](https://github.com/Automattic/wordpress-activitypub/commit/0804329b42674988af3ec0a924b452cc556b385a)
