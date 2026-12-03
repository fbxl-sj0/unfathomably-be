# Sharkey current-head patch review

Review date: 2026-10-24

## Snapshot candidate

- Repository: TransFem-org/Sharkey
- Branch queried: develop
- Snapshot cutoff: 2026-10-23T18:36:04Z
- Head at or before cutoff: a60574a5a62cd797c43b14fdfd663066eb9e646e
- Subject: fix(frontend): do not put a space before a mention added to an empty post form
- Upstream patch: [Sharkey commit a60574a5](https://activitypub.software/TransFem-org/Sharkey/-/commit/a60574a5a62cd797c43b14fdfd663066eb9e646e)

The patch changes the empty/trailing-whitespace test before inserting a mention
from a trailing-whitespace-only match to a match that also accepts the start of
the string. That prevents a mention selected for a blank post from acquiring a
leading space.

## Local comparison

The FE COMPOSE_MENTION reducer already trims existing text, appends the
normalized account mention, and joins non-empty parts with one space. An empty
composer therefore produces the mention followed by its intended trailing
space, without leading whitespace. The reducer tests did not cover this exact
case, so `src/reducers/compose.test.ts` now has a regression test for it.

## Disposition

`behavior-already-correct-regression-test-added`

The candidate SHA was resolved from the official develop history at the
snapshot cutoff. The saved CSV was intentionally not reopened, so this review
is excluded from the provisional unique-row tally until its repository,
branch, and SHA are joined against that CSV. No FE runtime behavior, BE source,
product changelog, or live service changed. Focused FE qualification passed:
`npm run test -- --run src/reducers/compose.test.ts` completed with 1 test file
and 51 tests passing.
