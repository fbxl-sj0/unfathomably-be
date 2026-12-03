# Upstream patch review - Batch AT

Date: 2026-10-23
Scope: NeoDB candidate 9a442fe from the 2026-10-01 ledger window.

## Candidate 9a442fe

Upstream commit: https://github.com/neodb-social/neodb/commit/9a442fe15cf158b55e56912a492be7e0d101ec50
Primary diff SHA256: b99edd1cc5bac32c88f9e217bf2e1bc2b7650b1dba1cc8ba67ebf3f0e51342f2

The patch updates NeoDB's Django catalogue cards and embedded post cards to use the site's discover palette and card tokens. It changes category, cover, title, metadata, rating and tag presentation, extracts common rating markup, and constrains the card's text column with `minmax(0, 1fr)` so a long title does not widen a two-column card. It adds no API fields or service behavior.

The native FE already renders cultural discovery as a full-width, stacked card using Unfathomably's theme tokens. It shows the real catalogue cover, category/type/date and source, item title, reviewer identity, review score against its supplied scale, community average and rating count, and collection state. `rating !== null` and `catalog_average_rating !== null` preserve a valid zero; the rating count is also rendered when present, including zero. Native catalogue lookup and member cards use the same application theme and responsive layouts. The upstream two-column CSS rule has no direct counterpart in the stacked cultural card, so importing its foreign SCSS would duplicate the FE's layout and theme system.

## Current source and qualification

The relevant canonical FE files match the refreshed FE QA capture byte-for-byte:

| File | SHA256 |
| --- | --- |
| `src/features/native-federation/native-discovery-article.tsx` | `7d3041c7aed9f7aee2516b462cd11d13d2d3443349fdefce2e6118b41ae1d226` |
| `src/features/native-federation/neodb-activity-discovery-panel.tsx` | `01e03de612542f699963261b6490946533ff6bf2e77c4c4ec30fb034dd6eef3d` |
| `src/features/native-federation/neodb-author-identity.workflow.test.tsx` | `34c4b8388bd45e664f416c4d5f53d6b28f45a656da29268fc45b97425a29eb4c` |
| `src/features/native-federation/catalog-discovery-panel.tsx` | `aa6fbe65172d81702b5ef45deab72a68815d633ca8d6112f8c4960d74d2fe25f` |
| `src/features/native-federation/neodb-collection-members.tsx` | `03f965c9f5b68866b2f97dd14817d897780b881c9268b31a4dc88320ae9bd7fc` |

The captured FE suite reported 3,942 tests across 485 files and a successful production build. The recorded scoped checks are not a browser layout or interaction receipt; strict dependency validation is also open because the capture host used Node 24.16.0 while the repository pins Node 26.12.1. This closes the native source comparison only; visual interaction and consolidated release qualification remain pending. No product source, changelog, build artifact, or live node changed in this review.
