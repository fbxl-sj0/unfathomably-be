# Upstream Matrix Patch Review, 2026-10-23, Batch W

## Mastodon navigation focus

- `82e58c73094f729f357b403fd422ee5beb809ab2`, `Redesign: Fix auto-focused search field messing with scroll position`: Mastodon skips its navigation focus target when React Router reports a history `POP` navigation, preserving the browser-restored scroll position.
- The Unfathomably FE tree has no corresponding `useFocusAfterNavigation`, `FocusTargetContext`, or history-action focus guard. Its navigation/focus architecture is different, so transplanting the hook is not a safe or useful direct port. This review does not establish that every local page preserves browser scroll; it only closes this exact Mastodon patch as no-port absent a matching focus-target path or reproducible local defect.
- No source, changelog, test, build, or deployment change was made.

Source: <https://github.com/mastodon/mastodon/commit/82e58c73094f729f357b403fd422ee5beb809ab2>
