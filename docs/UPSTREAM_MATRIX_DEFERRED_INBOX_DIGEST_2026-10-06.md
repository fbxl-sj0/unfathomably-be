<!--
Project: Unfathomably federation audit
File: UPSTREAM_MATRIX_DEFERRED_INBOX_DIGEST_2026-10-06.md
Purpose: Record signed-body hand-off repairs and executable qualification.
Responsibilities: Security boundaries, interoperability evidence and remaining gates.
Does not claim portable inbox support or a completed release.
-->

# Deferred inbox body validation

This continues the native comparison of Fedify
`2518e3bb163832f8150c2f186e3d59d99622ceac`. Its personal/shared
identity lesson led us to exercise our actual queued verification boundary.

## Repairs

- Preserve the compact digest values and validity flag produced by the body
  parser outside the ActivityStreams document. Activity JSON cannot supply
  trusted request context, and no second body or private key enters the job.
- Restore that proof during signature retry. Legacy signatures covering
  Content-Digest now retain the body evidence required by their verifier.
- Reject parser-invalid RFC 9421 request bodies before optimistic key retry.
  A previously authenticated assign cannot skip this body boundary.
- For historical jobs without explicit context, compare Content-Digest to the
  legacy Digest that the intake plug already replaced with the server-computed
  body hash. This depends on that intake provenance, not agreement between two
  arbitrary client headers. Jobs without the historical projection cannot
  invent missing proof.
- Reject malformed or partially populated trusted context before key refresh.
- Reuse common diagnostic fields for malformed signatures and unavailable keys
  without changing response status or omitting useful federation signal.

The controller, Federator and retry worker carry the same personal recipient
identity through JSON queue serialization. The actual cryptographic verifier
and incoming Pipeline are exercised for legacy Digest, legacy Content-Digest,
RFC 9421 and forwarded delivery. Forwarded posts use the canonical document's
content and recipient addressing, not merely the delivered wrapper.

## Evidence and limits

- 21 new tests plus 46 existing tests: 67 passed.
- Formatting and warnings-as-errors compilation passed.
- Strict Credo: 70 checks on six changed source/test files, zero issues.
- Original four runtime owners: 12 of the same 21 tests fail.
- One negative metadata-shape control raises ArgumentError because original
  jobs lack the new context. That test assumption is not represented as a
  production exception; the remaining negative failures are assertions.
- The exact nine-file qualified QA identity was restored and private
  PostgreSQL was stopped.

Key discovery and canonical fetch are isolated network boundaries. This proves
native signature and Pipeline behavior, not a real peer key-rotation exchange
or cross-node deployment. It does not advertise portable inbox support.

Both changelogs record the compatibility and security work. No frontend runtime
or API change was necessary. Consolidated release, matrix, migration/cache,
dependency/vendor security and HA/browser qualification remain open.

## Resource use

The existing private QA source, dependency cache and build tree were reused.
No full backup or new build tree was created. The largest staged input was
137,049 bytes. Compact evidence and original source indexes are retained;
obsolete launchers and unpacked staging are removed after restoration.

Evidence is recorded in `native-113-qualification.json` and its guarded
canonical source receipt in the audit state directory.

<!-- end of UPSTREAM_MATRIX_DEFERRED_INBOX_DIGEST_2026-10-06.md -->
