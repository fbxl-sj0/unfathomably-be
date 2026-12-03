<!--
Project: Unfathomably native workflow audit
File: UPSTREAM_MATRIX_NOTIFICATION_ATTENTION_2026-10-06.md
Purpose: Record responsive notification attention and announcement access.
Responsibilities: Accepted upstream lessons, native repairs and proof boundaries.
This file is not a production deployment or full browser qualification record.
-->

# Responsive notification attention: native-api-ui-101

## Source improvements

Pending follow requests now contribute to desktop, mobile and browser title
attention. Reading notifications does not make an unanswered request disappear.
The ordinary unread reducer excludes `follow_request` so the pending list and
its notification are not counted twice. Notification-only tokens retain their
unacknowledged request notifications when they cannot read pending relationships.
Group membership requests remain ordinary notifications, not account requests.

The existing mobile follow-request link now receives its known pending count.
Counts describe locally loaded pending entries; a next-page URL is not used to
invent a server-wide total. Credential and scope readiness govern both count
visibility and reads.

Both responsive navigation trees can be mounted together. Their initial reads
share a transient request claim rather than sending duplicate HTTP requests.
Follow-request fetches and pagination retain their public account-action names
and reducer events, but reject old account/token responses. A fresh initial
page supersedes an old pagination reply; pagination does not replace an initial
refresh already in progress. Owned failures release claims so a retry works.
Incoming requests refresh pending relationships even when their notification
is hidden or queued rather than immediately displayed.

Server announcements can now be opened and closed from the existing notification
toolbar and rendered in the main column. This avoids relying on the home-page
aside as the only placement. The toggle is capability- and credential-aware;
its open state is account-owned. It reuses the existing announcement panel,
cache/reaction implementation and reference schema rather than introducing a
second announcement renderer.

The documented announcement GET requires a user token, without an additional
read scope. Dismissal and reactions have separate write scopes; this change does
not bypass those APIs or redefine reading as permission to mutate an announcement.
[Official announcement API](https://docs.joinmastodon.org/methods/announcements/)

Finally, account-switcher list keys now belong to the returned `Link`, not only
to its nested button. The regression observes the real React console without
suppressing warnings.

## Upstream comparisons

- Mastodon `6511e595ecf36205a1745965de4563aaea67f9b6`: adopted pending-request
  attention and separate counting. Native navigation and browser indicators
  share a selector; the existing follow-request page remains the decision UI.
- Mastodon `0f5aa7194f2d533e64c025ee95c7d9860e524eb4`: the preceding checkpoint
  qualified acknowledged read and clear actions. This batch adds announcement
  access in the notification workflow while retaining native toolbar styling.
- Discourse `dc24a92d9d4209e45756917b546c4f84f3078da1`: operator-controlled
  display-name redaction remains a separate pending policy comparison.

## Qualification

The positive run passed 153 tests, including 41 new cases. Strict lint passed
for 17 touched frontend files. Existing announcement carousel, cache/reaction
and reference-schema tests are included, alongside the prior notification
read/session regressions.

Navigation tests render real desktop, mobile, menu and browser-title owners
with body/layout components stubbed. Page tests prove placement and state with
the announcement body stubbed; existing panel tests cover its separate behavior.
This is not proof of a rendered mobile browser's complete empty/loading/error
presentation, every backend's permissions or the full ten-minute browser soak.

The mocked-selector navigation harness initially reused the same JSX element,
preventing a simulated store change from re-rendering. Fresh elements corrected
the harness; those failures were not counted as production defects.

Exact original-owner failures, source hashes and qualification exits are recorded
in `native-101-qualification.json` under the existing audit state directory.
Ten small changed-file preimages total 119,116 bytes. No additional source,
dependency/build tree, database backup or media copy was created.

Consolidated tests/types/lint, dependency/vendor security, matrix gates, B-to-A
deployment and all accessible page soaks remain required. The retained legacy
renderer warnings from checkpoint 097 are not declared resolved by this distinct
account-switcher key repair.

<!-- end of UPSTREAM_MATRIX_NOTIFICATION_ATTENTION_2026-10-06.md -->
