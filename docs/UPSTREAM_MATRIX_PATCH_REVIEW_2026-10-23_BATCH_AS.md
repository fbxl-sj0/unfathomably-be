# Upstream patch review - Batch AS

Date: 2026-10-23
Scope: NeoDB candidate 3a3a07c from the 2026-10-01 ledger window.

## Candidate 3a3a07c

Upstream commit: https://github.com/neodb-social/neodb/commit/3a3a07c5c918d4ba0cb64d2ced935e09e0b88235
Primary diff SHA256: 7672c4288ad5400cde09249dcb096662ed4b575ad2dafbc926a6663a90f36e51

The patch adds author handles below timeline posts, feed events, group marks, and notification entries. Its regression covers the post author in the timeline, the notification actor and reply author, and the absence of a handle on the single-post page.

The native FE already exposes the account's display name and protocol address in account headers used by status rows. Notifications show a separate, visible address for the account that performed the action, derive that address for Mastodon, Nostr, ATProto, and Diaspora accounts, and omit actor wording for poll, reminder, and system notifications. NeoDB cultural discovery renders a cached `actor_acct` byline, retains a display-name fallback for older API responses, and keeps catalogue credits distinct from the reviewer or collection owner. These consumers cover the native presentation behavior without a NeoDB-specific code change or remote identity fetch.

## Current source and qualification

The following canonical FE files match the refreshed FE QA capture byte-for-byte:

| File | SHA256 |
| --- | --- |
| `src/components/account.tsx` | `f3441f94be27ec1cfd2876cc12c36b3e5575adceda404b65b4318c404c0ba111` |
| `src/components/status.tsx` | `4e2987e2585054c07a47a92846208f8817e13a4eaf2bc26fcbef15680c5a8e12` |
| `src/features/notifications/components/notification.tsx` | `2a0f63791ae786628b4afcc83d37256ec0afa7fa3da2512abfbe263f740cfeeb` |
| `src/utils/account-identity.ts` | `57bb21f8618ff5d993337163593330891c853b4b80394b04b87a6b3303ce1b02` |
| `src/features/native-federation/neodb-activity-discovery-panel.tsx` | `01e03de612542f699963261b6490946533ff6bf2e77c4c4ec30fb034dd6eef3d` |
| `src/features/notifications/components/notification-identity.test.tsx` | `7d367bb1794da9e22fb1fc3067b60e20c57fa170c9ffec5e0e98372b77daf2f8` |
| `src/features/native-federation/neodb-author-identity.workflow.test.tsx` | `34c4b8388bd45e664f416c4d5f53d6b28f45a656da29268fc45b97425a29eb4c` |

The captured FE suite reported 3,942 tests across 485 files and a successful production build. Strict dependency validation remains open because the capture host used Node 24.16.0 while the repository pins Node 26.12.1. This row closes the source comparison only; consolidated release qualification and HA rollout remain pending. No FE source, changelog, build artifact, or live node changed in this review.
