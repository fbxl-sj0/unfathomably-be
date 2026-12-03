# Upstream Matrix Patch Review 2026-10-23 Batch AB

## Scope

Reviewed the available snac2 changes in the current matrix window and checked
the Streams repository for newer commits than its recorded August 14 head.
Related Iceshrimp metadata and locally applicable security/workflow behavior
were also reconciled against the existing Unfathomably implementation.

## Applied

- Serialize Mastodon marker `updated_at` values as UTC RFC3339 instead of an
  unzoned naive timestamp. Marker timestamps are stored as UTC-naive values;
  the API now makes that timezone explicit. A view regression assertion checks
  the `Z` UTC designator.

## Reviewed, no direct port

- snac2's chunked-transfer parser correction belongs to its C HTTP parser;
  Unfathomably delegates HTTP parsing to Cowboy/Plug and has no equivalent
  parser surface to patch.
- snac2's token cleanup changes are already covered by bounded application,
  expired-token, and local-state cleanup workers. Its age-based cleanup cannot
  be copied safely because Unfathomably does not persist a reliable last-used
  timestamp; insertion age alone could revoke active sessions.
- snac2's RSS cache protections address a file-backed cache that Unfathomably
  does not use.
- snac2's application privacy/scope changes are already covered by explicit
  local API rendering and compatibility parsing for both `scope` and
  `scopes`. Its forwarding metadata change does not justify exposing or
  persisting additional request metadata here.
- snac2's PeerTube fallback was revised upstream after an overly broad
  `video/mp4` guess. Unfathomably already uses targeted PeerTube normalization;
  no broad fallback was copied.
- snac2's poll integer parsing change is specific to its C accessor and does
  not identify a corresponding unsafe conversion in the reviewed Elixir path.
- The Streams repository has no commits newer than its recorded August 14
  head in this review window.
- Iceshrimp.NET's temporary CA workaround was superseded by its Alpine image
  certificate update. Unfathomably already carries the explicit eMudhra
  compromised-key rejection, and its image pixel/dimension limits already
  have boundary coverage. Forgejo's commit patch pages required sign-in, so
  those inaccessible diffs are not claimed as patch-level reviewed.

## Qualification status

The focused marker view test was updated but not run in this batch. The
previous Windows test invocation encountered recursive Make behavior, so the
change remains unqualified until run through the supported backend test path.
The wider matrix audit remains open for patch-level review of source diffs
that were not publicly accessible.
