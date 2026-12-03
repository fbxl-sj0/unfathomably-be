# Native refresh and private-note checkpoint, 2026-10-06

This checkpoint records frontend changes in the canonical `unfathomably-fe`
tree. It does not claim backend deployment, full release qualification, or
completion of the retained upstream matrix review.

## Native changes

- Profile refresh forces account and selected timeline reads independently,
  includes pins only for the ordinary posts view, reports partial failures,
  and prevents departed profiles from producing feedback on the current page.
- Profile scroll ownership includes the account and selected timeline instead
  of sharing one viewport record across different profiles and views.
- Private notes own their autosave queue per account. Pending writes are
  serialized, newer drafts are coalesced, and background relationship refreshes
  cannot replace dirty, in-flight, or failed drafts.
- Leaving a note editor flushes a pending user edit without starting an automatic
  retry loop. Failed writes retain the draft and offer explicit retry. Saved
  feedback follows an acknowledged API success, not a resolved failure action.
- The direct-message page explains the confidentiality of server-stored messages.
  This is not a claim that every underlying bridge transport is unencrypted.
- Autoprefixer 10.6.1, PostCSS 8.5.29, and esbuild 0.28.2 were resolved once
  in the existing dependency tree. ESLint remains compatible with its plugins.

## Upstream comparison boundaries

Misskey's explicit profile refresh and dirty-note preservation informed the
native refresh and note repairs. The separate authenticated relationship-fetch
contract still needs full workflow qualification; an anonymous refresh must not
invent permission to call it.

Mastodon's private-message wording informed the confidentiality notice. Its
notification-policy wording remains a separate native comparison.

Gancio's shared dependency refresh informed the compatible native CSS/build
updates. Nested dependency ownership, current advisories, and the production
CSS/Vite pipeline remain release gates. WordPress ActivityPub's authored build
tool change was inspected; its large generated lockfile comparison is not
complete and is not closed merely because an unused build tool was identified.

## Completed focused qualification

| Scope | Passing cases | Expected test files | Strict source/test owners |
| --- | ---: | ---: | ---: |
| Existing lifecycle plus refresh/message changes | 92 | 14 | 5 |
| Note queue, editor, and save outcomes | 14 | 3 | 6 |
| Total non-overlapping scope | 106 | 17 | 11 |

Both runners require their exact test-file inventory and reject mandatory skips.
There are 24 new regression cases in this checkpoint. The CSS prefixing and
esbuild transform smoke checks use the installed dependencies, but do not stand
in for a production build, full typecheck, or browser geometry/interaction test.

Proof artifacts are retained in the owned checkpoint directory, including
`native-128-scoped-qualification.json`,
`native-128-notes-scoped-qualification.json`, and their manifests and reports.

## Resource and release boundaries

The dependency refresh added about 422 KiB. It reused the existing dependency
tree and skipped builds; no source clone, full backup, database copy, production
test post, or deployment was made for this checkpoint. Keep one essential
rollback preimage rather than generating another backup tree.

Full retained comparisons, consolidated backend/frontend tests, types and strict
lint, dependency/vendor security, protocol and migration/cache gates, rolling
backend deployment and one immutable frontend artifact, and authenticated and
anonymous ten-minute browser/backend soaks remain unfinished.

<!-- end of UPSTREAM_MATRIX_NATIVE_REFRESH_2026-10-06.md -->
