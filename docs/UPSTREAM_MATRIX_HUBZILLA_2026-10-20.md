# Hubzilla Matrix Review - 2026-10-20

## Source window

The official Framagit API reports `hubzilla/core`, branch `dev`, at
`9f270415c57fafae93abd3b8319d47fef9507b90` on 2026-10-20 06:44 UTC. The
Oct. 13-20 window contains 12 commit rows: nine code/configuration commits,
two merge commits, and one changelog-only commit.

Eight code diffs were reviewed and dispositioned. The `urlencode the mid`
patch remains open because the official Anubis-protected patch route
returns challenge HTML and the API diff route returned 404 for that commit.
The failed fetch is not treated as an empty or reviewed patch.

## Patch dispositions

- `7fe1f5ed2581a756bba597ef704734ada6374ab5` reclaims queue reservations with
  no worker PID. The local BE uses Oban, not Hubzilla's PID reservation table;
  `Oban.Plugins.Lifeline` is enabled and already rescues stale `executing`
  jobs. A second janitor requeue path would risk duplicate work. No source port.
- `880baa5796ca7be45649f61ac532ddc7c1cb5993` keeps an Event's place name in
  Hubzilla's event storage while retaining coordinates in its generic item
  location. Local ActivityPub Events store one embedded `Place`, including its
  name and coordinates, rather than duplicating the name into a second generic
  field. No source port.
- `c7c83982a8f712903fdcc54ae75537a7c1946978` obtains the channel identity for
  all item types but restricts ActivityPub packet caching and post listeners to
  posts. Hubzilla's internal item types are not equivalent to ActivityStreams
  object types; local group and event delivery already follows typed activity
  paths. No source port identified.
- `1c906eab03b3efb88cdd4638a024ea61a9bb3092` limits nested traversal in
  Hubzilla's DAV category view. The local Worlds/event and ActivityPub routes
  do not share that category-backed attachment path. No source port.
- `5a28f9413bec17c318af49d864ef4c7e92644116` and
  `da8e2343a6a216110c5345c69cedc75d48c50e7d` revise a Hubzilla channel query
  to select root items while excluding relationship verbs. The local group
  timeline explicitly applies its discussion-root filter and ActivityPub
  reply ancestry; copying the SQL predicate would not preserve those semantics.
  No source port.
- `f36a64458c9c9e9770def83c24131c001ffedaf0` removes an item-ID tie-breaker
  from Hubzilla's timestamp ordering. The local pagination contract orders by
  the unique Activity ID for keyset stability, so dropping that tie-breaker
  would risk duplicate or skipped rows. No source port.
- `6ab5a0e4b5f45f84f1921cc33c29c63b78b10e52` raises Hubzilla's PHP baseline
  to 8.4 and adjusts its CI matrix. It does not apply to the Elixir/OTP
  backend.

## Result

No runtime change was justified by the reviewed diffs. The one patch-level
open item is the URL-encoding change; do not infer its implementation from
the title alone. The current Hubzilla head is refreshed, but this does not
close Hubzilla's broader historical or matrix commit lane. No tests, build,
or deployment were run for this source review.
