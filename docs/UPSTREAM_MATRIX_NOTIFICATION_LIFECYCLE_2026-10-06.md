<!--
Project: Unfathomably upstream workflow audit
File: UPSTREAM_MATRIX_NOTIFICATION_LIFECYCLE_2026-10-06.md
Purpose: Record notification lifecycle lessons and their qualification limits.
Responsibilities: Source provenance, concrete repairs and remaining comparisons.
This document is not a release or production-deployment certification.
-->

# Notification lifecycle comparison: native-api-ui-100

## Changes implemented in the canonical frontend

- Markers advance notification read state only after a valid server response.
  Failed writes can be retried; an unrelated home marker cannot reset the
  notification boundary. Decimal IDs are compared without converting them to
  imprecise JavaScript numbers.
- Repeated streamed notifications do not increment unread counts twice.
  Successful clears also remove queued notifications and their counters.
- Fetch, clear and marker replies are bound to the requesting account URL and
  credential. Superseded fetches cannot restore a cleared mailbox, import an
  old filter result or mutate the next signed-in account. Credentials remain
  in transient operation ownership, not Redux actions or persistent storage.
- The notification page waits for credentials and fetches immediately when
  they arrive. Follow-request reads respect OAuth scope. Actions remain
  available for cached mailbox contents hidden by display filters, and a
  superseded pagination timer is cleaned up.
- Legacy Pleroma notification-read support remains available when the token
  lacks marker-write permission. Synthetic notification-group keys are not
  sent as numeric Pleroma IDs.

Mastodon's marker endpoint requires `write:statuses` for writes and returns
server marker state. That acknowledgement is a stronger boundary than merely
starting an HTTP request. The native read operation coalesces concurrent
requests but releases its claim after a rejection so retries remain possible.
[Official marker API](https://docs.joinmastodon.org/methods/markers/)

## Primary comparisons

- Discourse `e55e0489770888b4151bcb9447943014dd454566` narrows a mention
  fixture lookup to its topic. The portable lesson is explicit fixture
  identity: these regressions assert exact notification IDs and account-owned
  state rather than selecting the first response of a matching type. Its
  Rails-specific test query is not a native runtime defect.
- Mastodon `0f5aa7194f2d533e64c025ee95c7d9860e524eb4` restores notification
  actions. Read/clear lifecycle repairs above are qualified separately from
  the remaining announcement-control comparison. Unfathomably's announcement
  panel has a home-page placement; that alone does not prove workflow parity.
- Mastodon `6511e595ecf36205a1745965de4563aaea67f9b6` adds a follow-request
  indicator and avoids double-counting requests in attention badges. Native
  notification-page shortcuts already exist. Desktop notification badges
  still use the ordinary unread count, and the mobile follow-request link
  does not pass its existing count prop. Those remaining navigation questions
  are not closed by the page-readiness tests.
- Discourse `dc24a92d9d4209e45756917b546c4f84f3078da1` removes a display name
  when an operator disables names. Its policy comparison remains open; actor
  identity presentation is not evidence of a native name-redaction policy.

## Qualification and boundaries

The focused run passed 75 tests, including 36 new regression cases. Seven
selected behavioral checks fail against hash-guarded original source owners.
The source is substituted by a test-only Vite plugin; canonical files are not
reverted or copied into a second application tree.

The action tests use real notification actions and the notification reducer
with fake transport and credentials. Page tests exercise real page effects
and selectors with layout, post bodies and the virtual scroller stubbed.
They do not replace the full browser/backend soak or cross-backend matrix.

Recovered harness defects were corrected: instance metadata is a plain
object, a page-only test must not require unrelated chat settings, and queued
fake responses must be reset between cases. They are not production fixes.
Final strict-lint status, hashes and exact test identities are recorded in
`native-100-qualification.json` under the existing audit state directory.

Only six changed-file preimages, totaling 48,498 bytes, were retained. No new
source/dependency/build tree, database backup or media copy was created.
Consolidated qualification, remaining native comparisons, HA deployment and
the ten-minute browser/backend soak remain required.

<!-- end of UPSTREAM_MATRIX_NOTIFICATION_LIFECYCLE_2026-10-06.md -->
