# Federation matrix patch review: Discourse and source refresh (batch 63)

- Refreshed official GitHub history since the October 1 snapshot for Discourse,
  Mbin, and Misskey. Misskey's latest head remains
  `70ac647faa6e131ed75bc54183c63914fc69d7e6`, already screened in batch 59;
  it is not counted again.
- Patch-reviewed `discourse/discourse@94586bf2945b4683ae14bd712fd4ee10935a56dd`.
  Discourse explicitly enables mobile autocorrect on both plain-text and rich
  composer surfaces. The Unfathomably FE Lexical composer lacked that attribute,
  so `ComposeEditor` now sets `autoCorrect="on"`, with a focused DOM test.
- The other four most recent Discourse core commits were screened by metadata
  only: chart theme-color resolution, leaderboard-period preservation, AI model
  admin consolidation, and SVG icon overflow. They do not currently map to an
  identified local workflow defect and remain outside this patch-level review.
- Patch-reviewed Mbin `15f44139007c8038b04074035e5a3f945384af7c` and
  `9597a5d3685e0e79e538a61fb0b69816da9c852a`. The first constrains Mbin's own
  grid children to prevent oversized content from widening its sidebar; the
  second extracts Mbin-specific Sass layout helpers and adds stable notification
  row selectors. Our FE uses Tailwind utilities and has no matching Mbin page
  structure, so neither change supports a safe direct port. The remaining three
  returned Mbin commits were screened by metadata only.
- The initial Gancio lookup used a stale GitHub alias and returned 404. The
  official developer documentation identifies `https://framagit.org/les/gancio`;
  its `main` branch was refreshed and reviewed in batch 64. The host mismatch
  is resolved, not an outstanding project gap.
- Focused FE test, lint, and full matrix qualification remain pending. No
  deployment is claimed.
