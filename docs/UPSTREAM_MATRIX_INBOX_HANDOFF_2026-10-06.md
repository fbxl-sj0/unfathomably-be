# Inbox completion and durable handoff comparison

This is a scoped native comparison, not a claim that the entire application
matrix, HA deployment or browser soak is qualified.

## Reviewed primaries

- Fedify `282c63812d13c1fd694cead1baf35a480c24d351` assigns completion to one
  HTTP ingress boundary rather than completing nested telemetry observations.
- Fedify `8ddde7bd6f7b7e98043618c597c9f344faaf936b` warns about delivery promises
  that can be abandoned when a short-lived request runtime ends.
- Fedify `ba956881c86fe4ca0846c16ddfaa9b7429e0ebbbb` and
  `bb645217090301e4fbb8e9d51da9280e47222fac` describe scalar JSON-LD quote
  references, malformed optional references and AT Protocol record identifiers.

## Native delivery repair

Unfathomably runs in long-lived BEAM processes and hands incoming work to Oban.
It does not need a JavaScript promise linter or Fedify's observation class.
However, its HTTP boundary ignored Oban insertion errors and acknowledged
activities that had not become durable. Shared, addressed and failed-signature
retry inboxes now acknowledge only successful handoffs. Rejected insertions
return HTTP 503 with a short `Retry-After` instead of claiming acceptance.
Follower synchronization is scheduled only after the main job is accepted.
Uniqueness conflicts retain the existing successful acknowledgement: the job
already exists and must not be duplicated merely to satisfy the sender.

Queue diagnostics use the existing bounded error-category logger. They do not
print rejected private activity bodies or database changeset payloads.
Exceptions are not swallowed, and worker retry behavior is unchanged.

## Existing optional quote boundaries

`CommonFixes.fix_quote_url/1` already accepts bounded HTTP references supplied
as strings, `@id`, `@value` or `id` scalars. It removes malformed optional
references without rejecting the parent post, preserves explicit withdrawals,
and keeps canonical alias precedence. BookWyrm quotation passages are not
mistaken for object IDs.

The generic ActivityPub ObjectID type remains HTTP-only. Native AT Protocol
ingestion maps record references through `ATProto.Store` to existing local
activities; outgoing quotes use record strong references when a mapping exists.
This is not proof that every incoming bridged `at://` quote representation is
covered. That comparison remains open rather than widening security-sensitive
actor/object validation or declaring cross-protocol quote hydration complete.

## Qualification boundaries

The focused handoff regressions execute real Federator job construction and
replace only the Oban insertion boundary. They cover acceptance, rejection,
retransmission, duplicate acknowledgement, invalid requests and log redaction.
They neither publish production test content nor run received activity workers.
Qualification reuses the existing private social-b QA source, dependencies and
PostgreSQL instance, isolated from production networking and databases.

Consolidated strict qualification, federation lanes, HA deployment and browser
soaks remain required before global completion.

<!-- end of UPSTREAM_MATRIX_INBOX_HANDOFF_2026-10-06.md -->
