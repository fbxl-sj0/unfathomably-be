# Upstream Matrix Patch Review 2026-10-19, Batch 44

## Owncast source reconciliation

- The official Owncast release list contains both v0.2.5 and v0.3.0. The former is a real historical release; v0.3.0 was published later and is the current matrix target.
- `0.25` is ambiguous shorthand for v0.2.5, not a separate source copy or a current target. Earlier audit wording that treated v0.2.5 as a mistaken/nonexistent version is corrected by this record and by `UPSTREAM_OWNCAST_RECONCILIATION_2026-10-19.md`.
- Canonical BE and working-tree `unfathomably-owncast-smoke.sh` hashes match exactly: `CE1029A430EF46C6223C3F96ADDCC1DFB4C349CFD0B6E0DABA9EF18C45B29C1C`. Both pin `owncast/owncast:0.3.0`. FE has no separate Owncast smoke implementation. There is no code-copy merge to perform.
- Primary source: [Owncast releases](https://github.com/owncast/owncast/releases).

## Hubzilla

- Refreshed the `hubzilla/core` `dev` head to `1c906eab03b3efb88cdd4638a024ea61a9bb3092` on 2026-10-19 and screened the eight newest commit entries.
- Patch-reviewed `7fe1f5ed2581a756bba597ef704734ada6374ab5` (release a queue reservation when the recorded worker PID is absent), `880baa5796ca7be45649f61ac532ddc7c1cb5993` (do not duplicate an Event's location name into the generic item location), `5a28f9413bec17c318af49d864ef4c7e92644116` (select root items by parent identity), and `1c906eab03b3efb88cdd4638a024ea61a9bb3092` (treat category browsing as flat).
- The missing-PID repair targets Hubzilla's own worker reservation table. Unfathomably uses Oban, configures `Oban.Plugins.Lifeline`, and its janitor deliberately excludes `executing` jobs from cleanup. No equivalent stale-reservation defect was demonstrated, so no duplicate worker-recovery mechanism was added.
- Event-location separation is coupled to Hubzilla's parallel generic-item and event storage. Unfathomably builds an ActivityStreams Event with its structured `location`; this patch alone does not prove an inbound duplication defect in our model. No runtime change selected.
- The category path and root-item query are local Hubzilla storage/UI concerns, not portable federation behavior.
- Primary diffs: [worker reservation](https://framagit.org/hubzilla/core/-/commit/7fe1f5ed2581a756bba597ef704734ada6374ab5), [Event location](https://framagit.org/hubzilla/core/-/commit/880baa5796ca7be45649f61ac532ddc7c1cb5993), [root items](https://framagit.org/hubzilla/core/-/commit/5a28f9413bec17c318af49d864ef4c7e92644116), [flat category view](https://framagit.org/hubzilla/core/-/commit/1c906eab03b3efb88cdd4638a024ea61a9bb3092).

## Streams

- The current Codeberg API head is `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e` (2026-08-14). Screened the eight newest commit entries and patch-reviewed `cde71321d9d7e8c37a333286a5aefa5300773d21` (ActivityStreams sanitization and storage handling for groups) and `a21953d6d4a4231300ce0582b20f57f28acadb64` (centralized encode/decode of ActivityStreams objects).
- The storage refactor addresses PHP's ambiguity between JSON-encoded strings, URI strings, arrays, and scalar values. Unfathomably validates and persists typed JSON maps through its Elixir/Ecto object path rather than this PHP double-encoding interface. No equivalent defect or safe direct port was established.
- Primary diffs: [group object handling](https://codeberg.org/streams/streams/commit/cde71321d9d7e8c37a333286a5aefa5300773d21), [ActivityStreams storage helper](https://codeberg.org/streams/streams/commit/a21953d6d4a4231300ce0582b20f57f28acadb64).

## Forgejo experimental monitor

- Screened the 100 newest Forgejo commit records returned by the Codeberg API and found no commit subject mentioning ActivityPub, ForgeFed, or federation. Refreshed head: `cf64767a1e4a9e209f9e885d55a2254ec3b7d481` (2026-10-19).
- Patch-reviewed `b00a6fc9a7f158b978b5c78f0ab6f1998f3482ae`, which lets mirror pushes ignore deletion attempts for protected non-AGit pull-request refs while preserving hard failures for unauthorized writes. This is Forgejo's Git ref and authorization model, not an ActivityPub behavior to import.
- Primary sources: [Forgejo commit](https://codeberg.org/forgejo/forgejo/commit/b00a6fc9a7f158b978b5c78f0ab6f1998f3482ae), [Forgejo 17.0 release](https://forgejo.org/2026-10-release-v17-0/).

## Outcome and limits

- This batch screened 116 recent commit entries across three source repositories and patch-reviewed seven selected commits. The entry count is per-source-page, not a deduplicated matrix-wide total.
- No BE or FE runtime defect was established. No source changelog, test, build, deployment, or production change was warranted by this batch.
- The overall matrix census remains unreconciled at 52 behavior lanes versus 53 source rows. Do not report a global percentage. Continue with the next unreviewed source head and keep the Batch42 webhook qualification pending on a supported POSIX runner.
