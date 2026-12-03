# Friendica private-message group-recipient review

Review date: 2026-10-24

## Snapshot candidate

- Repository: friendica/friendica
- Branch queried: develop
- Snapshot cutoff: 2026-10-23T18:36:04Z
- Head at or before cutoff: d66d9be7eb530585cb0ce116ba33974b53aa1045
- Subject: Issue 15829: Disallow sending private messages to groups
- Upstream patch: [Friendica commit d66d9be7](https://github.com/friendica/friendica/commit/d66d9be7eb530585cb0ce116ba33974b53aa1045)

The patch excludes community contacts from Friendica's private-message
recipient list and private-message contact-search results. It does not change
ActivityPub delivery or public group posting.

## Local comparison

Unfathomably's account API exposes `actor_type`, and the FE mention normalizer
preserves it so Group actors can be distinguished from Person actors. The
direct-message composer uses the same mention-autocomplete path as other posts,
so a Group actor could be selected as a private recipient.

The FE now filters resolved Group actors from autocomplete only when composer
visibility is Direct. It retains those actors for public and group-post
workflows, and uses the filtered collection for both rendering and keyboard
selection. This is a picker safeguard, not a backend prohibition: no broad
ActivityDraft rejection was added, so API compatibility and ordinary group
posting remain unchanged.

## Disposition

`implemented-and-qualified-in-fe`

The candidate SHA was resolved from the official develop history at the
snapshot cutoff. The saved CSV was intentionally not reopened, so the candidate
is excluded from the provisional unique-row count until its row join is
reconciled. FE source and changelog changes are qualified:

- `npm run test -- --run src/features/compose/editor/plugins/autosuggest-plugin.lifecycle.test.tsx`: 16/16 passed.
- `npm run check`: passed.
- `npm exec -- eslint --no-cache --max-warnings 0 src/features/compose/editor/plugins/autosuggest-plugin.tsx src/features/compose/editor/plugins/autosuggest-plugin.lifecycle.test.tsx`: passed.

No BE source or live service changed.
