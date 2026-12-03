# Mastodon patch review: home pagination and IME composition

Window: Mastodon commits from 2026-10-13 through 2026-10-20.

## Dispositions

- `f65db5bf245d7914f489f9af4336ef01d009f6f6` fixes permitted home-feed
  parameters in Rails strong parameters and adds max/since/min cursor specs.
  No matching gap was found in Unfathomably: the home timeline controller tests
  already cover adjacent `min_id` pages and recent `since_id` results. No
  duplicate controller abstraction was added.
- `0d10e7b3d956e391d4e40e1ae0ef265152ccca85` handles Safari and IME key events
  reported as key code 229 even when `isComposing` is false. Unfathomably's
  Lexical autocomplete intercepted Arrow, Tab, and Enter without a composition
  guard, unlike its chat and spoiler inputs. The FE now leaves composition
  events to the editor and has a lifecycle regression for key code 229.
- `c9f4bb23ea528f7613adb81356848a22a60af0ea` warns before closing a tab with a
  changed Mastodon composer. Unfathomably's editor persists drafts locally, so
  ordinary navigation does not need a warning. Its `beforeunload` guard warns
  when non-empty draft storage fails, which is the actual data-loss case. The
  focused FE `draft-lifecycle.test.tsx` suite passed 7/7. Closed as existing
  behavior; no redundant ordinary-navigation prompt was added.

## Progress

- Mastodon Oct 13-20: 10 of 103 commits fully dispositioned, 1 partial, and 92
  untouched. These counts do not include the separate 2025 history or the
  unresolved historical SHA ledger.
- The IME source change and regression test are in canonical FE but have not
  been run, built, or deployed.

<!-- end of Mastodon patch review -->

## Mastodon 7-day vertical text pass (2026-10-20)
- Patch-reviewed official commit 77f42b61dbdc35b9ed4c621f4b729202fddca6ed (vertical writing for mn-Mong). Unfathomably already carries status language through both immutable and plain status renderers, but had no vertical layout.
- Implemented the language-specific layout in both FE renderers. Only collapsed timeline cards receive the 10-line height clamp; detail and expanded text remain unclipped. Added a focused regression case for mn-Mong versus mn-Cyrl; not run.
- Commit 16524aaba202d60c63419d81175ab4a9cf30ac0e patch was screened for v2 admin-report i18n argument narrowing; local mapping remains pending and is counted partial.
- Mastodon Oct 13-20 remains a 103-commit corpus. The focused draft lifecycle suite passed 7/7 and closes the composer-warning candidate by existing behavior. The full/partial/untouched aggregate is not recomputed because this receipt's row-level dispositions conflict with its older aggregate snapshot; exact SHA reconciliation remains open. No full build or deployment was performed.
