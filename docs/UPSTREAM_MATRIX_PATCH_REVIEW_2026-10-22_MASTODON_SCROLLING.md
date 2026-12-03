# Matrix head review: Mastodon scroll containers

- Repository: `mastodon/mastodon`
- Head reviewed: `9390d7d2f285926260c3c5c0b4fd06c726aebc70`
- Upstream commit: [Fix superfluous scrollbars in media modal and search results page](https://github.com/mastodon/mastodon/commit/9390d7d2f285926260c3c5c0b4fd06c726aebc70)
- Patch scope: three files; shared scrollable-list component, search results, and component styles.

## What changed

The commit removes a second `Scrollable` wrapper around search results and makes the reusable `ScrollableList` own the viewport. It adds an optional `noSnippet` property and applies `data-nosnippet` to each internal viewport state. It also hides horizontal overflow on the relevant status-card style.

## Unfathomably disposition

No direct patch selected. Unfathomably FE uses `react-virtuoso` in its `ScrollableList`, rather than Mastodon's Ember `Scrollable` component. The review did not establish that our search or media-modal pages have the same nested scroll ownership or visible scrollbar defect. Blindly adding `overflow-x: hidden` could also clip content without proving that it is unwanted.

Reusable lesson: a page should have one deliberate owner for scrolling, and crawler directives belong on the actual content viewport. Revisit only with a locally reproduced nested-scroll or snippet-indexing defect.

No source, changelog, build, lint, test, or deployment change was made for this commit.
