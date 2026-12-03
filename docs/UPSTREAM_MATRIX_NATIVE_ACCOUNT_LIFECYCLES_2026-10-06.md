# Native account lifecycle comparison

## Scope and status

Two retained peer comparisons were inspected at patch level. The basic native
deletion retry handling and reblog-mute migration already existed; this batch
does not recount them as new implementations. The added repairs cover direct
worker credential revocation, concurrent destination preferences and self-mutes.
Full release, protocol, cross-node and deployment qualification remains pending.

## Forgejo credential-dependent deletion

- Commit: `de404702a4723eb193bb99c284043d426d40e24c`.
- Primary: official Forgejo mirror patch, SHA-256
  `a317df750e22cbf4a4159e285a068d9bbe30f85b7c86328c2a7223d4b31babda`.
- The initial Codeberg response was a traffic-limit message, not a source patch.
- Peer change: delete scoped token/integration child records before their parents.
- Native account deletion deliberately retains finalized tombstoned users. Pending
  users can be physically removed. Ordinary `User.delete/1` already revokes OAuth
  credentials, but direct `User.perform(:delete, user)` previously bypassed that
  step. It now revokes local tokens and authorizations, closing streams before slow
  activity cleanup. Database exceptions still reach the retrying worker.
- This repair does not claim complete protocol-bridge credential teardown or a
  new equivalent of Forgejo's repository-specific integration tables.

## Sharkey incoming boost preferences

- Commit: `cfbac4c54f042120efe4568c691078fe768cb16f`.
- Primary patch SHA-256:
  `1d882b8cbc806b17bace6f456420bd4c812e920c5bad7f3f218c253e0c4f0bda`.
- Peer change: preserve viewers' renote mutes when the muted account moves.
- Native migration already copies only active local viewers' boost mutes in
  batches of 100. The old existence check followed by a replacing insert could
  overwrite a destination preference written between those operations.
- The destination unique key now uses a PostgreSQL conflict predicate: active
  preferences remain untouched; expired rows may inherit the original deadline
  without changing their identity. Destination self-mutes are excluded before
  copying, so one invalid relationship cannot halt other viewers' migration.
- Conditional upserts and intentional stale/no-update results follow the
  [Ecto Repo insert contract](https://ecto.hexdocs.pm/Ecto.Repo.html#c:insert/2).
  Returned ignored structs are not treated as refreshed database records.
- Original relationships, mute deadlines and the existing Move authority checks
  remain intact. The deterministic SQL interleaving test is not cross-node proof.

## Audit identity correction

The apparent `user.ex` divergence was an audit lookup mistake, not new source
work. Its current identity was already present in the native-134 receipt under a
forward-slash path and in native-116's `CurrentSHA256`. A secondary `SHA256` field
described older bytes. Current identities must take precedence and filesystem
paths must be normalized before comparison. The current canonical source and
private QA source matched; no recorded source was reverted or overwritten.

## Scoped qualification

- All 23 required cases passed across three exact files, with 19 new cases,
  no missing registrations, skips or duplicate case identities.
- The dependent web-push subscription case proves child removal when a token
  is revoked. Other users' credentials and the shared application remain intact.
- Warning-as-error compilation and formatting passed for all four changed
  owners. The child-record test reused the same compiled runtime.
- The private PostgreSQL fixture was stopped after both runs. The initial
  transfer was 32,057 bytes; the additional test transfer was 3,142 bytes.
- No full source, dependency, build or database tree was copied; no production
  social action or deployment was performed.

## Remaining qualification

- Full authorized incoming Move delivery, independent-connection preference
  races, retries, follower migration and cross-node behavior.
- Wider bridge credential/dependent-row teardown, full BE/FE release tests,
  dependency/vendor security, migrations, rolling B-before-A deployment and
  every accessible authenticated/anonymous page's ten-minute browser/backend soak.

<!-- end of UPSTREAM_MATRIX_NATIVE_ACCOUNT_LIFECYCLES_2026-10-06.md -->
