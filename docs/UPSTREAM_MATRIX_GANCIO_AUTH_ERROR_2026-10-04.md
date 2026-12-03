<!--
Project: Unfathomably peer-matrix audit
File: UPSTREAM_MATRIX_GANCIO_AUTH_ERROR_2026-10-04.md
Purpose: Record the native authentication and error-feedback adaptations.
Responsibilities: Primary references, security boundaries and scoped proof.
This file does not certify the full release, dependencies or HA deployment.
-->

# Gancio authentication and error-feedback comparison

## Primary changes

- `780639a0b171a04e8934e9ac4a27cf8a997e7e65`: reload the active user for a
  saved session instead of trusting its stored account snapshot.
- `32adff460119950f55aff3f1de7e69215235e7a3`: extract useful API error text
  for the administrator federation interface.

Complete primary GitLab diff captures and their hashes are retained with
checkpoint `native-api-ui-069`. The native adaptations below do not copy
Gancio's runtime, database model or session format.

## Backend authority boundary

OAuth loads the token and active account together through a database join.
Password authentication checks the persisted password hash before accepting
credentials. The common account boundary reloads the persisted account before
checking activation, confirmation, approval and staff authority. A missing
account loses its authenticated identity; a database failure does not authorize
the request using a cached fallback.

The common boundary deliberately performs an indexed account lookup even when
another authentication plug supplied a user. This avoids granting authority to
a stale peer-node cache or an earlier assigned struct. The added lookup is not
represented as free, and the full HTTP/WebSocket/HA release checks remain due.

The operator-secret route intentionally uses a virtual administrator without a
database account. A successfully verified secret binds that exact identity in
request-private state. Only that unchanged virtual identity may bypass the
persisted-account lookup. Submitted request parameters cannot mint this grant,
an already assigned user does not receive it automatically, and it cannot
override a persisted account's current roles.

## Frontend feedback boundary

`apiErrorMessage` accepts useful nonblank API, OAuth and problem-detail text,
including already parsed client error bodies. A blank `error` field no longer
hides a useful `message`. Malformed JSON, HTML, accessors and broken streams
fall back to the supplied UI message rather than throwing another exception.

Cloned-response decoding is limited to 64 KiB and one two-second deadline.
Displayed messages are limited to 1,600 characters. These limits bound this
helper's work, not the complete HTTP transport or a caller's original response.
The original response remains available to its owner. Clone cancellation is
not awaited because a tee branch can wait for its untouched original branch.

## Scoped qualification

- 19 new backend authority tests and 32 existing authentication controls passed.
- 22 new FE error-parser tests and 16 book-workflow controls passed.
- Strict BE compilation, owner formatting and FE owner lint passed.
- The old authentication reference failed 18 of 19 new cases. One failure calls
  the newly introduced helper API and is not counted as a pre-existing behavior
  defect. The reference was recovered from the previous isolated QA source;
  its pre-edit size is known, but a separately captured original canonical hash
  was not available for that one file.
- Private PostgreSQL stopped successfully. No production accounts, posts,
  relationships or tokens were written, and no HA deployment occurred.

This is scoped evidence, not the consolidated release gate. The separate
Gancio geocoding-isolation and event-HTML comparisons remain open.

<!-- end of UPSTREAM_MATRIX_GANCIO_AUTH_ERROR_2026-10-04.md -->
