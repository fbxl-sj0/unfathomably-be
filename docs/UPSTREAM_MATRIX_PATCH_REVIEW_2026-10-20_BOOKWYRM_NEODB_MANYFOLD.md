# Matrix Review: BookWyrm, NeoDB, and Manyfold

Review date: 2026-10-20
Commit window sampled: 2026-10-13 through 2026-10-20 UTC

## Bounded counts

- NeoDB: 5 commits in the queried window. Three behavior patches were reviewed. The remaining two were a dependency update and a Weblate translation update, screened by subject only.
- Manyfold: 98 commit records were returned for the window. The sampled subjects include dependency automation, text/Markdown viewing and editing, and development-environment maintenance. This is not a full patch review; all 98 remain open for detailed disposition.
- BookWyrm: two relevant pull requests were compared with local book workflows. The review was limited to the relevant routing, series, nullable-edition, and error-response changes; it is not a claim that the full weekly BookWyrm history is reconciled.

## Findings and dispositions

### NeoDB

- `46d9c4251f98cd04ccf616518190903d54bcae9f` ignores malformed podcast `last` timestamps rather than passing a bad string into a date query. The Unfathomably book-catalogue endpoint already rejects invalid `before` cursors with HTTP 400, and `book_catalogue_controller_test.exs` covers that boundary. No source change is needed for this analogue.
- `dc8ea89b88e451737c950d0594ba4289683fd6d6` adds bulk conversation-read UI and an API action. Unfathomably already exposes `POST /api/v1/conversations/read` and the FE already offers “Mark all as read.” No duplicate feature is needed.
- `7c834971285b2cd243ae68ef6ccda018e267289b` adds recommendation-source filtering and a paginated dismissed-recommendations list. This is specific to NeoDB's personal recommendation subsystem; no equivalent local recommendation workflow was identified, so it is deferred rather than ported as an isolated endpoint.

### BookWyrm

- PR `#4134` repairs ActivityPub series resolution and canonical series-page redirects, tightens literal `.json` route matching, and adds error-status coverage. Local book records currently carry series as plain metadata rather than as a first-class, navigable federated Series object. This is a genuine capability gap, not an equivalent implementation. The appropriate next implementation is a separate Series catalogue object and membership relationship, not a cosmetic link around the current text field.
- PR `#4214` guards recommendation rendering when a Work has no default Edition. The local shelf/catalogue workflow chooses a Work and Edition explicitly and does not dereference a default edition in that path, so there is no equivalent crash established by this review.

### Manyfold

- The sampled changes add plain-text/Markdown file viewing and editing in Manyfold's owner-controlled model workspace. The viewing workflow may inform safe previews, but editing a remotely owned federated file is not compatible with our authority boundary. The 98-commit window still needs systematic subject classification and patch review before this lane can be closed.

## Updated work queue

- Matrix: 52 mapped behavior lanes; the latest reconciled checkpoint remains 36 reviewed and 16 pending reconciliation. This batch does not increment that global numerator because repository-to-lane SHA joins are incomplete.
- Mastodon, 2026-10-13 through 2026-10-20: baseline 103 commits, 7 full reviews, 1 partial, 95 untouched. Seven later reviewed candidates still need SHA deduplication against that baseline; the plausible untouched range is 88-95, not a closed count.
- Mastodon 2025: 119 subjects, 6 patch-reviewed, 113 still needing patch dispositions.
- API/UI ledger: 1,412 rows, 206 previously marked stale or unreconciled; this count needs revalidation and is not additive to commit queues.
- Cross-project history: 1,412 commit rows across 33 project/branch streams; no reconciled cumulative reviewed numerator yet.
- Other known blockers: one Hubzilla diff remains inaccessible; Funkwhale's exact commit count remains unknown behind Anubis.

## Next implementation priority

Implement first-class BookWyrm Series support end to end: bounded remote resolution, Series identity and ordered Work membership, useful local navigation, and regression coverage. Preserve the existing rule that adding catalogue records or changing a private shelf does not publish an unsolicited timeline post. Do not close the lane merely by exposing the current free-text series label.
