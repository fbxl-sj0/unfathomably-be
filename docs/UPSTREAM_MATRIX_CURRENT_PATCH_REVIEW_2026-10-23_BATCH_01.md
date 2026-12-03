# Current matrix-head patch review, 2026-10-23

This review is a separate workstream from the legacy 1,412-row ledger. Do not
merge its commit counts into the legacy disposition totals.

## Workstream status

- Legacy ledger checkpoint: 1,372 dispositioned, 40 open, 1,412 total. Batch AF
  was reconciled against the canonical ledger and agrees with its recorded
  Gancio disposition.
- Current-head snapshot: `UPSTREAM_MATRIX_HEADS_2026-10-23.csv` contained 54
  refs across 53 projects. The captured delta was 40 commits across 9 changed
  refs. This is the snapshot reviewed for this batch, not a fresh all-ref
  refresh.
- Current patch lane: 1 of the captured 40 commits reviewed; 39 remain in that
  captured delta. Refresh all refs before treating this count as current.

## Reviewed commit

- Project: Mastodon
- Commit: [`b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3`](https://github.com/mastodon/mastodon/commit/b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3)
- Subject: Use UTS58 instead of Twitter-text.
- Finding: the FE compose counter relied on a static, stale TLD regex. That
  under-counted URLs and remote mentions on internationalized domains.
- Adaptation: use UTS #58 URL extraction and public-suffix-aware host checks in
  the compose counter. Normalize remote mentions before URL replacement so an
  IDN mention is not partially consumed as a URL. The replacement matcher
  avoids lookbehind to remain compatible with the FE's supported browsers.
- Dependency: pin `@agulbra/uts58` 0.2.3. Version 0.2.4 was published on
  2026-10-20 and was blocked by the repository's seven-day Yarn package-age
  gate at review time. The gate was preserved; 0.2.3 is the mature compatible
  release and its API passed the focused runtime tests.
- Backend disposition: no backend change in this slice. The backend already
  resolves IDN actor hosts, and the Ruby extractor changes are not a direct
  port to this Elixir codebase. No separate backend regression was established
  by this commit review.

## Qualification and rollout

- Focused FE tests: `counter.test.ts`, 6 passed.
- Targeted ESLint: `counter.ts`, `counter.test.ts`, and `url-regex.ts`, clean.
- Full TypeScript check: intentionally stopped after about three minutes at
  approximately 3.2 GB resident memory, before producing diagnostics. It is
  unqualified, not a pass.
- Not deployed to social-a, social-b, or .41.

## Remaining work

Continue the current-head patch audit independently of the historical ledger.
First refresh all matrix refs and derive a new exact delta; then review and
record each current commit once. Keep the legacy ledger's 40 open rows as a
separate queue and counter.
