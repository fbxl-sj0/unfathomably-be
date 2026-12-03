# Current matrix patch review, 2026-10-23, batch 02

This batch continues the current-head patch task. It is separate from the
legacy 1,412-row Native API/UI ledger; the two queues have independent counts.

## Reconciled workstream status

- Legacy Native API/UI ledger: the latest canonical status entry, Batch AJ,
  records 1,376 dispositioned and 36 open out of 1,412. This batch does not
  change that ledger.
- Current project-head review: the preceding explicit checkpoint was 12 of 51
  project heads fully reviewed. The Mastodon head was completed here, advancing
  this measure to 13 of 51, with 38 project heads remaining.
- Captured commit delta: the saved 2026-10-23 02:34Z snapshot contained 40
  commits across 9 changed refs. Batch 01 had reviewed Mastodon's UTS58 commit
  `b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3`, or 1 of those 40.
- Mastodon then advanced from `559688e153ce3a50b26e327bfe488743da99f3dc` to
  `aafbc4b6b64bf503d8178823d2b9f36f1f010e3f`: 7 commits ahead, 0 behind.
  The first commit is the already-counted UTS58 change; the other 6 commits
  are post-capture additions and were patch-reviewed in this batch. The
  combined known cohort is therefore 46 distinct commits, 7 reviewed and 39
  not yet reviewed. This is a minimum, not a refreshed matrix-wide denominator;
  refresh all refs and join exact SHAs before treating it as the current total.

Do not add the project-head count to the commit count. They measure different
coverage: completed project heads versus exact commit patches.

## Exact Mastodon commit dispositions

Previous Mastodon head: `559688e153ce3a50b26e327bfe488743da99f3dc`.
Reviewed head: `aafbc4b6b64bf503d8178823d2b9f36f1f010e3f`.
The official compare reports 7 commits ahead and 0 behind.

- `b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3`, UTS58 URL extraction: already
  adapted in the FE in Batch 01. The package-age guard remains intact; version
  0.2.3 is used rather than the too-new 0.2.4. Counted once in the 40-commit
  snapshot, not again here.
- `08962ec74f56b366c8a10b39f05c681d32cbf59a`, Kaminari/Ruby lockfile update:
  no Ruby dependency owner in the BE or FE; no port.
- `bda2d3c418910de56e86b6ec37cad44eb51f3103`, AWS SDK for Ruby lockfile
  update: no corresponding Ruby runtime or dependency owner; no port.
- `7fec8becae3792559ef8b7fd2f729f574f05f325`, Ruby 4.0.8 and setup-ruby
  workflow update: Ruby runtime and documentation changes do not transfer to
  the Elixir BE or Node FE; no port.
- `60de3f82135e87381152db782935626bae856e94`, merge-conflict GitHub Action
  bump: repository-specific CI behavior, not a product or portable workflow
  change; no port.
- `8179db49adb98060baa7037b95c196c555ba4257`, Crowdin translation update:
  translation-only content has no runtime behavior and is translator-owned;
  no blind catalog copy.
- `aafbc4b6b64bf503d8178823d2b9f36f1f010e3f`, Redux DevTools and timeline
  scroll-state cleanup: bounded DevTools history to development, and avoid
  dispatching duplicate timeline-top updates when repeated scroll restoration
  reports the same state. Both behaviors have appropriate FE counterparts and
  are implemented below.

## FE implementation and qualification

- `src/store.ts`: Redux DevTools are development-only and retain at most 1,000
  actions.
- `src/features/ui/components/timeline.tsx`: repeated synchronization skips a
  `scrollTopTimeline` dispatch when the store already contains the same top
  state.
- `src/features/ui/components/timeline.autoload.test.tsx`: regressions cover
  both changed and unchanged timeline-top synchronization.
- `CHANGELOG.md` records both changes under Unreleased.
- Focused Vitest: 4 tests passed. Targeted ESLint: clean.
- Full TypeScript qualification remains open; the prior run was stopped after
  about three minutes at approximately 3.2 GB resident memory without
  diagnostics. No full production build or deployment was performed here.
- No backend runtime change was justified by this Mastodon patch range.

## Next work

1. Refresh all configured matrix refs, resolve remaining inaccessible heads,
   and compare exact SHAs against both the 40-commit capture and later updates.
2. Review each distinct current patch once and update the current-patch queue
   without changing the legacy ledger count.
3. Continue the legacy Native API/UI queue independently from 36 open rows.
4. Keep full FE/BE release qualification and deployment separate from focused
   candidate tests; neither is claimed complete by this review.

## Primary upstream references

- Mastodon compare:
  https://api.github.com/repos/mastodon/mastodon/compare/559688e153ce3a50b26e327bfe488743da99f3dc...aafbc4b6b64bf503d8178823d2b9f36f1f010e3f
- Latest Mastodon patch:
  https://github.com/mastodon/mastodon/commit/aafbc4b6b64bf503d8178823d2b9f36f1f010e3f.patch
