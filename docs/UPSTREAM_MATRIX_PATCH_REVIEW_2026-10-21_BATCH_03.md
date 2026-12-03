# Upstream Matrix Patch Review, Batch 03

Reviewed 2026-10-21. This batch records current-source checks and verified
existing backports. It does not close any project lane whose full commit
history or local behavior has not been reviewed.

## Pleroma

Official repository: <https://git.pleroma.social/pleroma/pleroma>

- Current `develop` head retrieved from the official Forgejo API:
  `687fa6e1b222ec3ebd1d7eb400b579ea86333312` (2026-10-04). The head is a
  documentation merge; the latest five branch commits screened here were
  documentation and captcha dependency changes.
- Upstream `6a5ca6213a7965094769b7e51658c958984972ce` enables
  `Oban.Plugins.Reindexer` on a weekly schedule to reduce `oban_jobs` index
  bloat. The canonical BE already configures that plugin at `@weekly` and
  resolves Oban 2.24.1, so no duplicate change is needed.
- Upstream `1db2b99e4873a5196cbbb393c294419e10045a15` renames the notification
  group-key migration from a 2026 timestamp to `20200602125217`, ensuring it
  precedes the notification-type backfill. The canonical BE already has
  `20200602125217_add_group_key_to_notifications.exs` followed by
  `20200602125218_backfill_notification_types.exs`; ordering is already correct.
- Upstream `820e80bdc791630a29fa53fc79a78fb11fb5ede3` fixes a private-function
  name typo in `IdempotencyPlug`; no behavioral port is implied by that change.
- Upstream `3b3aad606508ecf1801a24420143d700c4cf01c6` scopes idempotency cache
  entries by method, path, caller/token/scopes, and privilege configuration,
  and skips caching passwordless-admin creation responses. This is a security
  review candidate; local equivalence has not been established in this batch.

## Castling.club

Official source: <https://github.com/stephank/castling.club>

- Current `main` head retrieved from its official Atom feed is
  `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` (2026-06-09), a dependency-upgrade
  merge. The leaf update adds a seven-day npm package-age gate and updates
  runtime/toolchain dependencies. The FE already has the equivalent seven-day
  Yarn `npmMinimalAgeGate`, so no duplicate config change is needed.
- The official project describes its chess workflow as challenges and moves
  sent through ActivityPub replies. The latest commits inspected here do not
  change that protocol behavior.

## Bonfire Cooperation and ForgeFed

- The official Bonfire Cooperation repository's latest retrieved head is
  `66f7354e8bea6dc22d17879f66da832ed6e1f2d4` (2026-08-14), a dependency
  update. Its earlier `0e92be485ef4b0f084f02af310abd31c3b7c4e9d` fixes
  flavour-install copying when destinations are symlinks and installs
  flavour-specific static assets/themes. No equivalent local flavour installer
  was identified for a safe port.
- The official ForgeFed spec repository's latest retrieved head is
  `1d78dce2b483ba292fe7ee1de6732c0105f95914` (2026-05-03), a typo fix. The
  latest behavior-bearing spec change reviewed here is the 2025 pull-mirror
  protocol. It remains experimental scope for our software-world workflow;
  no partial implementation was added.

## Still open

- Compare Pleroma's idempotency cache isolation fix against the canonical BE
  implementation before deciding whether to backport it.
- Continue current-head and patch review for the remaining matrix projects;
  these entries do not establish a matrix-wide completion count.
