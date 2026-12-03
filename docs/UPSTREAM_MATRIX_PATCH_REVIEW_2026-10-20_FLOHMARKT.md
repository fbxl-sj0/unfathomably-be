# Upstream Matrix Patch Review: Flohmarkt

## Scope

- Repository: https://codeberg.org/flohmarkt/flohmarkt
- Current branch head: `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`
- Head date: 2026-09-10
- Review depth: the two latest commits at the current branch head; this is not a full historical audit.

## Commit dispositions

- `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` keeps the `tag-cloud` container in `templates/item.html` even when an item has no tags. Flohmarkt's page script needs a stable element when the first tag is added. Unfathomably's Worlds UI renders tag state through React from the current object; it does not mutate a conditional server-rendered tag-cloud element. No direct port is justified.
- `66d6025ecfdc92292cfd31e486185fee9087241c` uses the updated `newitem` title and ID when composing a Flohmarkt marketplace-message notification after an item update. That notification and item model have no direct counterpart in Unfathomably's status update path. No safe direct port is identified.

## Result

Both head commits are dispositioned. No runtime change was made because the fixes depend on Flohmarkt's Jinja/JavaScript page and marketplace-message model. The result is a current-head review only; older commit windows remain part of the separate historical audit queue.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_FLOHMARKT.md -->
