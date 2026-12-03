# Upstream Matrix Patch Review 2026-10-23 Batch AI

## Scope

Reviewed Mitra commit [`36617bff64cf1eda63a4e2fcc5d875e68e65eb8b`](https://codeberg.org/silverpill/mitra/commit/36617bff64cf1eda63a4e2fcc5d875e68e65eb8b), `Preserve groups containing posts during empty-profile cleanup`.

Mitra's patch changes the profile cleanup query to retain an actor when an object row has `group_id` equal to that actor profile. Its object table has an explicit group foreign key.

## Native counterpart

Unfathomably's `Pleroma.Object` schema stores ActivityPub object content in JSONB `data`; it has no `objects.group_id` column. Incoming group posts carry their group identity in that object data. The Note ingestion tests verify that group actors supplied through `attributedTo` and `target` are persisted in `object.data["audience"]`.

The existing remote-profile cleanup covers that representation in two places:

- `RemoteActorRetention.referenced?/1` checks authored activities and live, non-Tombstone objects for actor references in `actor`, `attributedTo`, `owner`, and `audience`. It handles scalar and embedded `{"id": ...}` values, including arrays.
- The stale-actor selection query retains Group, Service, and Application actors when a remote Create activity addresses that actor. The late check reuses the same current retention policy immediately before changing the profile.

The existing retention tests cover Group profiles referenced through each of the four JSONB fields, with scalar, array, map, and map-array forms. They also cover a resource that arrives after candidate selection. Separate ingestion tests cover group identity persisted from `attributedTo` and `target`.

## Current-source evidence

All five canonical files below match the refreshed BE QA capture at `E:\codex-state\unfathomably-be-qa-refresh-20261023T080721Z-r5\source`:

- `lib/pleroma/object.ex`: `7B2E48474A583797C41006718428209AC0535FF9AC94621725AE6DB57FE6FBB3`
- `lib/pleroma/workers/cron/remote_actor_retention.ex`: `C3963D9DFBC06AAF0C68DEDD39158C005954A4CB333ECE13B5CEEC7B156DB6C6`
- `lib/pleroma/workers/cron/remote_post_cleanup_worker.ex`: `A67C880CA2B9D36AA21DE86DC925C6B1DED28DF778ECA720FAFEA93DBEB4B7C6`
- `test/pleroma/workers/cron/remote_actor_retention_test.exs`: `CBF0A59ED998A832D600169D82B3C53ECEB3EA07A3CE3B0A3E824F24F9C78D1D`
- `test/pleroma/web/activity_pub/transmogrifier/note_handling_test.exs`: `2B517E079BD9A4054CD662B6421A986A36289A046A7A7B56BE5504467C0079F4`

The refreshed full BE run ended with 12,604 of 12,623 tests passing, 19 failures, and 107 excluded. It used OTP 29.0 while the project pins OTP 29.1.1. No candidate-only test run was made in this review; the non-green suite is not recorded as a candidate pass. Full BE release qualification remains open.

## Disposition

Updated the exact ledger row to `native_remote_group_profile_retention_existing_jsonb_coverage_closed`. The Mitra change has an equivalent native retention path through object JSONB references, so no product source or changelog entry is needed. Canonical source and deployment qualification remain governed by the BE release gate.