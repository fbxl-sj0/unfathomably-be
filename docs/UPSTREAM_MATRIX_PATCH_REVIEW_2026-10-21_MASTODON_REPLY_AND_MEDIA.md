# Mastodon current-head patch review: reply and media behavior

Date: 2026-10-21

## Reviewed upstream changes

- [`28b3695b6bcc8eb53e7b7bd443dfc3383d91dade`](https://github.com/mastodon/mastodon/commit/28b3695b6bcc8eb53e7b7bd443dfc3383d91dade) distinguishes a private reply from a new direct message in the composer and offers context-aware switch labels.
- [`867206c6834cc143afd286259435d362e7cdcccc`](https://github.com/mastodon/mastodon/commit/867206c6834cc143afd286259435d362e7cdcccc) fixes the media modal opening with the full attachment collection and selected index.
- [`baab7b8768d4e88037b3875672f416fe5c0897bc`](https://github.com/mastodon/mastodon/commit/baab7b8768d4e88037b3875672f416fe5c0897bc) schedules filtered-notification cleanup when a batch of notification requests is dismissed.

## Local disposition

- Ported the context-sensitive `Reply privately` label to the FE's Direct visibility option only while `in_reply_to` is set. It changes presentation only; the existing Direct audience and delivery path are unchanged.
- The FE already passes the complete attachment collection and selected index to its media modal, so the upstream media-modal correction was already satisfied and required no code change.
- No backend equivalent was ported for filtered notification-request cleanup. The Mastodon change relies on its `NotificationRequest` and filtered-notification lifecycle; this review did not establish an equivalent local bulk-dismiss path, so adding a cleanup job without that mapping could delete the wrong notifications.

## Qualification status

Source edits were not built or tested in this batch. No server deployment was requested or performed.
