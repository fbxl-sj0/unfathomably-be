# Upstream Matrix Patch Review 2026-10-23 Batch AH

## Scope

Reviewed Mastodon commit `f0c4e511da63989fa4c4209885b03f2d2a4f61d3`, subject `Status redesign: Don't show "to You" when you are the author of a message`. The official patch changes Mastodon's `app/javascript/mastodon/components/status/header.tsx` and `app/javascript/mastodon/locales/en.json`.

The patch changes the redesigned direct-status header when the current account authored a message. It selects the first mention that is not the current account, labels the message with that recipient, avoids a direct header when the mention list is empty, and clamps the remaining-recipient count.

## Native counterpart comparison

Unfathomably FE has no `StatusRedesignHeader`, `message_to_me` or `message_from_me` message keys, `to You` header, or `mentions.length - 1` recipient arithmetic. Its current direct-conversation row passes only the latest status ID into `StatusContainer`. `otherAccounts` is a deprecated unused prop. `Status` renders the post author through `AccountContainer`; `StatusReplyMentions` renders reply context only when `in_reply_to_id` is present. The Mastodon self-recipient label and negative-count cases therefore do not exist in the native interface.

The current files below match the full FE QA capture:
- `src/features/conversations/components/conversation.tsx`: `79981F13BDD6146B9E82130F5B8B3F79EF7A7890D40CCECE245AB4BF9864DEF5`
- `src/features/conversations/components/conversation.test.tsx`: `4192B7369C9C51138CBD8A3DE3998F215414F216E040CA875BCDB1DE89603362`
- `src/features/conversations/components/conversations-list.tsx`: `15C10AFB4D14D7A22C8EC7F031F7FAD114C1911A2C67C76D0F88E3D207139A80`
- `src/containers/status-container.tsx`: `3EDC630F437CE5B3029F9609F346BFA057DAD4E791BF978EC69234847498E745`
- `src/components/status.tsx`: `4E2987E2585054C07A47A92846208F8817E13A4EAF2BC26FCBEF15680C5A8E12`
- `src/components/status-reply-mentions.tsx`: `B9B5DA7B6391D4F20674D753A096C810034F66EBFAF3D9FE70DFA25E628ADB40`
- `src/components/pure-status.tsx`: `50FF8B78A5D09A096877F902AC9C986953A72DD84891490204FBB06DD946C4C3`
- `src/components/pure-status-reply-mentions.tsx`: `17779A45BF8C5F91AB8637C2627F2A665C7AD4A3C98A43221791D9DAC5ADA82E`

The captured FE suite passed 3,942 tests across 485 files and completed the production build. FE strict qualification remains pending its pinned Node 26.12.1 runtime. The canonical FE changelog has newer shared-owner edits than the capture; it was preserved and is not needed for this no-port disposition.

## Disposition

The exact ledger row is now `foreign_mastodon_redesigned_status_header_no_native_counterpart_closed`. The selected Native API/UI tally advances from 1,373 dispositioned / 39 open-revalidation to 1,374 / 38 / 1,412 total. The current selected open cohort has 38 rows covering 58 distinct candidate markers. No product source, changelog, or live node changed in this review.

