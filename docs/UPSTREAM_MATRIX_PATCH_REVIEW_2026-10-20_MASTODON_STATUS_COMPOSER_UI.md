# Mastodon status and composer UI patch review - 2026-10-20

This receipt covers five patches from the Oct. 13-20 Mastodon window. These
dispositions are SHA-specific. They do not revise the aggregate window count
until the receipts are joined against the existing ledger.

## Patch dispositions

| SHA | Upstream change | Local disposition |
| --- | --- | --- |
| `c9f4bb23ea528f7613adb81356848a22a60af0ea` | Warn before closing a page with changed composer state. | No direct port. Unfathomably persists account-owned drafts and warns before unload only when a non-empty draft could not be saved. This protects recoverable drafts without warning on every unsaved-but-already-persisted edit. The focused storage-failure regression now spies on the actual in-memory `window.localStorage` adapter used by the test harness. |
| `8ca3605db0e8e03359d890d63316c9c7341bc3cc` | Render a quote-aware status in grouped notifications. | Already covered by the shared status renderer: a resolved `actualStatus.quote` is rendered through the local `QuotedStatus` component. The notification and quote component suites pass; no Mastodon-specific notification component is needed. |
| `6fa8cd61e5298c89d973045b19ce46422b23d05a` | Associate composer guidance with the editor, expose required/invalid state, and refocus after publish errors. | Implemented locally. The editor returns focus on the transition into `aria-invalid`, in addition to its existing help, required, and invalid relationships. A focused Lexical-editor regression covers the transition. |
| `1457eb25dec717f1eed68850f20f393266ffa5fb` | Change Mastodon's non-interactive media-alt badge typography and alignment. | No direct port selected. The patch is specific to Mastodon's redesign class and token system; it changes no attachment semantics or accessibility relationship in the ActivityPub payload. |
| `a556c5154969ea2569b8d5a650d64e8347abd2eb` | Refine status headers, pinned badges, edit history, and text wrapping. | No direct port selected. Local status text already uses `break-words`; pinned posts have an accessible pinned label; status edit history is already available through the comparison workflow. Mastodon's redesign-specific grid and menu styling do not map directly to the local component system. |

## Qualification

- FE focused suites: 28 tests passed across compose draft lifecycle,
  compose accessibility, notifications, and quote rendering.
- The follow-up focus-on-error, compose accessibility, and draft-lifecycle
  suites passed 11/11; file-scoped ESLint passed for the changed editor and test
  files.
- The draft-loss guard test previously failed because it spied on
  `Storage.prototype.setItem`, while the test setup installs a custom
  `window.localStorage` adapter. The test now intercepts that adapter directly
  and proves the before-unload warning when persistence fails.
- The aggregate Mastodon window count is intentionally unchanged until exact
  SHA deduplication is complete.
- No backend runtime code or production deployment was changed in this review.
