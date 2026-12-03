# Matrix Patch Review Batch 64: Discourse Current Heads

## Source heads checked

- Discourse core, main: 3f2bf92368c78a7fa9a755f3d046adf35dd4459b, committed 2026-10-19T23:05:06Z.
- Discourse ActivityPub, main: d89d1b0131bbce4dc4102b1409f797be39b41961, committed 2026-10-19T10:03:43Z. This translation-only head was already patch-reviewed in Batch 58.
- Sources: https://api.github.com/repos/discourse/discourse/commits?per_page=5 and https://api.github.com/repos/discourse/discourse-activity-pub/commits?per_page=5.

## Discourse core recent commit dispositions

- 3f2bf92368c78a7fa9a755f3d046adf35dd4459b resolves theme CSS colors before giving them to canvas charts. This FE has no Chart.js or chart-canvas reporting surface, so there is no applicable port.
- ba38637a8e0f3d5ec34585fe58ab6ab9abe37f03 preserves a gamification leaderboard's configured default period when saving another field. This project has no equivalent leaderboard editor or model, so no direct change is justified.
- 08a56b5b11e2cc99ab808d2d5cd8318f4fadbb03 consolidates Discourse AI model administration and preset flows. Unfathomably has no corresponding AI model administration subsystem; the plugin-specific UI is not a reusable federation improvement.
- 0fdc20224927208ddc190baa8a96b3bb95f0b8b0 makes generated SVG symbols overflow their viewBox for browsers that clip glyphs. Unfathomably renders icons through inline SVG and icon-font components, not the generated symbol sprite path changed by this commit.
- 94586bf2945b4683ae14bd712fd4ee10935a56dd enables autocorrect on both mobile composer implementations while keeping autocomplete disabled. Unfathomably FE already sets autoCorrect="on" on its Lexical editable and has a focused regression test at src/features/compose/editor/autocorrect.test.tsx. No duplicate patch is needed.

## Result

The two previously unrefreshed Discourse source rows now have current-head evidence. The latest ActivityPub plugin commit is already covered by Batch 58; the five current Discourse core commits were screened above. No additional product change or changelog entry is warranted. This receipt covers these two repositories only and does not resolve the aggregate matrix head-refresh count, which remains inconsistent between the continuity ledger and later source-refresh notes.