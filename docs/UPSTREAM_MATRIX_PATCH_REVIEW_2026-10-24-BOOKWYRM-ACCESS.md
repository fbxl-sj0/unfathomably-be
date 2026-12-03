# BookWyrm access-control review, 2026-10-24

## Upstream findings

- BookWyrm advisory [CVE-2026-86113](https://github.com/advisories/GHSA-4p9p-pq58-9cvp) describes an IDOR in `edit_readthrough`: an authenticated user could alter another reader's progress, dates, and progress mode by guessing sequential record IDs. The advisory says affected releases include versions through 0.9.1.
- BookWyrm PR [#4148](https://github.com/bookwyrm-social/bookwyrm/pull/4148), merged 2026-09-09, adds permission checks for status interactions and editing, federation-server administration, and session logout. Its tests include denied interactions with private statuses and ownership checks for session logout.

## Unfathomably comparison

- The book shelf API scopes writes and removals to `conn.assigns.user`; its write endpoints require `write:statuses`.
- `BookShelfEntryOwnershipTest` submits another account's entry ID and owner ID while updating the same book URI. It verifies the caller receives a separate entry, the original reading progress remains unchanged, and removal only removes the caller's entry.
- `CommonAPI.favorite_helper/2` checks `activity_visible_to_actor/2` before creating a Like. `CommonAPI` regression coverage verifies that an unrelated account cannot favorite or boost a direct status.

## Disposition

No analogous defect was found in these inspected Unfathomably paths, so no source change is warranted for this lane. The existing owner-scoped shelf model and status visibility gate already enforce the relevant invariants. This is a scoped source comparison, not a complete audit of every authenticated route. The tests above were inspected but not rerun in this review batch.

## Qualification state

- Source changes: none.
- Changelog changes: none; this review found no behavior change to announce.
- FE package state: untouched. A previous pnpm attempt changed package placement under `node_modules`; recovery remains pending user direction.
- Deployment: none.
