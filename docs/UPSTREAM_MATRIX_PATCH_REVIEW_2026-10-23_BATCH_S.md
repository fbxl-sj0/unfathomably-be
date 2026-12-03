# Upstream matrix patch review, batch S

Date: 2026-10-23

## Lemmy current history

- Main head reviewed: `45b6505800a51468c2eaa535ca3b35b060c0946f`
  (<https://github.com/LemmyNet/lemmy/commit/45b6505800a51468c2eaa535ca3b35b060c0946f>).
- Scheduled-post privacy changes filter the public post/comment ActivityPub
  routes and profile/search/RSS view queries until publication. Unfathomably
  stores an unpublished draft as a user-owned `ScheduledActivity` row containing
  request parameters. The worker creates the post through `CommonAPI.post/2`
  only when due, in the transaction that removes the scheduled row. No local
  Post, Comment, or Activity exists to leak before that transaction, so the
  query and route guards have no direct local counterpart. No source change.
- The same commit removes a timing assertion's diagnostic string from a Lemmy
  test. That loses failure context and is not adopted.
- Also reviewed Lemmy `f462da567f1555d76ef0055617f96b5d061a6b3e`
  (<https://github.com/LemmyNet/lemmy/commit/f462da567f1555d76ef0055617f96b5d061a6b3e>),
  which removes the restriction against blocking a local admin. Unfathomably's
  `User.block/2` has no admin-role rejection; users already may block admins.
  No source change.
- Lemmy `c863b1605468662a3aaeae966e57447f9c90c35a`
  (<https://github.com/LemmyNet/lemmy/commit/c863b1605468662a3aaeae966e57447f9c90c35a>)
  replaces a Rust custom verifier that accepted every database certificate with
  the Mozilla root set. The local repo uses Ecto/Postgrex and has no matching
  Rust verifier to port. Runtime PostgreSQL TLS configuration was not audited
  in this patch review; do not treat this as a database-TLS all-clear.
- Lemmy `714f08ed806202a09559b293ab36489910f3bf8b` adds a Rust
  `unsafe_code = "forbid"` workspace lint. This is language-specific and was
  previously dispositioned as no-port.

## Misskey streaming counterpart check

- Misskey stream change `8802b29c1336a29c39dfcdd98a1045b9bdef36e6`
  (<https://github.com/misskey-dev/misskey/commit/8802b29c1336a29c39dfcdd98a1045b9bdef36e6>)
  consolidates renote reaction projection, caches per-user WebSocket activity
  updates across connections, disables WebSocket compression, and limits frames
  to 1 MiB. The inbound frame cap is already implemented in Unfathomably. Its
  status stream uses the shared visibility-aware `StatusView` projection, and
  its last-active tracking is HTTP-request based rather than a per-socket
  interval, so neither helper refactor has a missing local runtime equivalent.
  Antenna fanout changes are Misskey-specific.
- Misskey security dependency update `fbd637afce6321294c3fcc289adad622c0722780`
  updates npm `sanitize-html`. The FE lock/manifests do not contain that package;
  this does not establish parity with the separate Elixir HTML sanitizers.

## Disposition

- These exact changes have been compared with local behavior; no product source
  or changelog edit was justified in this batch.
- No tests, builds, lint, synchronization, deployment, or live-service checks
  were run. Current-head and historical workload counts remain unchanged until
  exact predecessor receipts are reconciled.
- Continue with another not-yet-reviewed exact matrix head; keep the runtime
  database TLS audit separate from this source-level no-port conclusion.
