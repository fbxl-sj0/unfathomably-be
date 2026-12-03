# Native discovery publication boundaries

Date: 2026-10-05

This comparison follows Pixelfed commit
[`d2435551fd62b1139facdd79dc590f18f862ad1c`](https://github.com/pixelfed/pixelfed/commit/d2435551fd62b1139facdd79dc590f18f862ad1c).
Its partial-status guards prompted a separate review of our discovery serializer,
following the frontend readiness and filter repair recorded in checkpoint 095.

## Local repair

`NativeStatusReferences` owns discovery-to-status association. It does not fetch
actors, discover providers, authorize remote publication, or change provider
protocols. `NativeDiscovery` delegates association to this boundary.

- Known private, blocked, inactive, invisible, or deleted publications are not
  retained as metadata-only fallback cards after their status is excluded.
- Activity and object identifiers are checked against cached local Create
  activities and the existing visibility and user-block rules.
- Provider-supplied status IDs are removed before verified local IDs are added.
  Both atom and string aliases are handled, including conflicting JSON keys.
- Missing cached authors do not receive a renderable status reference. Genuine
  standalone catalogue records and text-only public publications still work.
- Malformed UTF-8 and NUL-bearing identifier fields are removed from the result
  as well as excluded from SQL lookup. Credential-bearing and unbounded URLs
  are not treated as canonical publication identities.
- Cached Tombstones are respected even when there is no Create envelope.
- Existing domain-block follow exceptions remain intact.

All 17 provider branches retain their existing dispatch and execution behavior.
Strict-lint refactoring did not disable checks, reduce limits, or add dependencies.

## Scoped qualification

The exact original discovery owner failed all five selected regression tests:
private fallback leakage, blocked fallback leakage, untrusted local status IDs,
conflicting string IDs, and a NUL-containing PostgreSQL lookup parameter.

The repaired version passed 26 new tests and seven existing Funkwhale/chess
controls, for 33 passing tests. Formatting, 70 strict Credo checks, and the
warning-as-error compile also passed. The fixtures reject network requests.

An invalid test-factory name and strict-refactor harness mistakes were corrected;
those failures are not counted as original-code defects. The existing isolated
QA tree was reused and its private PostgreSQL server was stopped after each run.
Only the 85,294-byte original discovery owner is retained as a source preimage.

## Remaining work

This is scoped evidence, not consolidated release or deployment qualification.
The dependency/vendor/security review, complete matrix gates, HA deployment,
and browser soak remain open. Provider query validation and the relationship
between catalogue metadata and instance-wide moderation policy remain separate
assessment items. Provider totals are advisory and are not recalculated as
private-content counts by this repair.

<!-- end of UPSTREAM_MATRIX_NATIVE_DISCOVERY_VISIBILITY_2026-10-05.md -->
