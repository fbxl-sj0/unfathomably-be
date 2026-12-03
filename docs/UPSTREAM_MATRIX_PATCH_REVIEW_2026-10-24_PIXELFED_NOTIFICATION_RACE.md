# Pixelfed notification deduplication race follow-up

Review date: 2026-10-24

## Upstream change

Pixelfed PR [#7481](https://github.com/pixelfed/pixelfed/pull/7481), merged
inside [PR #7451](https://github.com/pixelfed/pixelfed/pull/7451), protects the
notification identity tuple (`profile_id`, `actor_id`, `action`, `item_id`,
`item_type`) with a database unique index. The migration collapses historical
duplicates before adding the index. The insert path catches a duplicate-key
failure from `firstOrCreate` and reloads the winning row; its regression checks
both the database constraint and the losing-insert path.

The architectural lesson is that a select-then-insert helper alone does not
serialize concurrent deliveries. The database must enforce the deduplication
key, and only the process that actually creates the row should trigger
notification side effects.

## Portability and local disposition

The upstream rescue checks SQLSTATE `23000`. That is not a safe literal to copy
into Unfathomably's PostgreSQL/Ecto path; PostgreSQL reports unique violations
with a different SQLSTATE. The portable part is the unique constraint and an
adapter-appropriate conflict-aware insert or explicit unique-constraint
handling, followed by loading the exact winning row. Do not suppress unrelated
constraint failures as deduplication races.

Local schema evidence: migration
`20260810120000_enforce_notification_event_uniqueness.exs` already adds a
unique `(user_id, activity_id)` index, removes historical duplicate events,
and preserves unread state when consolidating them. This is the native
event-level invariant for Pleroma notifications; adding Pixelfed's five-column
index would be redundant and could change notification identity semantics.

Disposition: `database_invariant_present; winner_only_fanout_verified; exact_conflict_hardening_applied`.
The source trace confirms that the named PostgreSQL unique constraint reloads
the winning notification, while `create_notification/3` streams only rows
returned as newly created; `stream/1` is the shared WebSocket and push boundary.
This pass tightened recovery to require the exact
`notifications_user_id_activity_id_index` unique-constraint metadata, so a
different changeset failure cannot be masked by an existing row. A focused
regression covers that unrelated-failure case; the existing duplicate-insert
regression covers winner lookup. The schema was already correct, so no
migration or second index was added.

The current-head and historical CSVs were not modified. Source and changelog
changes are in the canonical BE tree. The focused test has not run to ExUnit:
the available CT133 runner uses OTP 27 with checked-in vendor BEAMs built for
OTP 28, causing Elixir's compiler type checker to fail before tests start. No
deployment was made.
