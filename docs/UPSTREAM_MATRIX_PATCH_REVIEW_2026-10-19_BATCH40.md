# Upstream matrix patch review: Batch 40

Date: 2026-10-19

## BookWyrm last-editor attribution

- Upstream: `bookwyrm-social/bookwyrm`
- Observed merge head: `67adbe9d5a98` (PR #4222)
- Source commits: `f57a3e400b99258d0649af246b7924b375690728` and
  `266b4a43d5dec17cb3844931041e9175e7b57ce3`
- Primary source: https://github.com/bookwyrm-social/bookwyrm/commit/67adbe9d5a98
- Finding: BookWyrm records and presents the person who last edited shared
  bibliographic metadata. Its web form sends an editor identifier; that detail
  is not copied because Unfathomably already derives `lastEditedBy` from the
  authenticated ActivityPub authoring path.
- Local gap: The BE persisted `lastEditedBy` but omitted it from the bounded
  catalogue discovery DTO, so the FE could not present the provenance.
- Change: The BE now returns a reference only for a cached active account that
  is not blocked by the reader or their domain policy. Editor resolution is
  included in the existing bounded page query and does not affect whether the
  bibliographic record itself is visible. The FE renders the safe reference as
  a profile link.
- Coverage: Added BE discovery and endpoint assertions, a blocked-editor
  non-leak regression, and an FE panel workflow test.
- Qualification: Pending focused BE/FE tests; no deployment claimed here.

## Focused qualification update

- FE: corepack yarn exec vitest run src/features/native-federation/book-catalogue-panel.test.tsx passed, 24 tests.
- BE: mix format --check-formatted passed for the four changed Elixir files. Mix emitted the existing no-git-tags and local-dev-config notices; exit status was 0.
- BE behavior tests were not run on this Windows host. The known native :majic dependency requires POSIX headers, so backend behavior remains unqualified here.
- No deployment was performed.
