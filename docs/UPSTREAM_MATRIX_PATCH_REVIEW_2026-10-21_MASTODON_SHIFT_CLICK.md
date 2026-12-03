# Mastodon matrix patch review: Shift-click menu behavior

## Upstream change

- Mastodon PR [#41189](https://github.com/mastodon/mastodon/pull/41189), merged
  as `043b0cca5689467626c07d3da2b2a5866d862f21`, passes mouse events through
  menu open/close callbacks and uses that event to keep Shift-click quick
  reblog from opening the menu.
- The recorded Mastodon head `4f6c5afd1d7e71437ba50a3e4ef2c620987acc0d` is a
  descendant of the merge commit (10 commits ahead, none behind).

## Local comparison

- `unfathomably-fe/src/components/dropdown-menu/dropdown-menu.tsx` checks
  `onShiftClick` before opening or closing the menu, invokes the quick action,
  and returns without toggling. Ordinary clicks follow the normal toggle path.
- `unfathomably-fe/src/components/pure-status-action-bar.tsx` supplies the
  quick reblog action only when the interaction policy permits it.
- No runtime port was needed. The existing dropdown tests covered keyboard
  Shift+Tab, but not the pointer Shift-click contract.

## Disposition

- Added a focused regression asserting that Shift-click invokes the quick
  action and leaves the menu closed, while an ordinary click opens it.
- This is supplemental patch-level evidence; it does not change the
  repository-head review numerator or close another matrix lane.
- The focused FE test has not yet been run in this continuation.
