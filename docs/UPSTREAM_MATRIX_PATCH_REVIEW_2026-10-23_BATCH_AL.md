# Native API/UI NeoDB podcast duration comparison - 2026-10-23

## Foreign patch

Reviewed NeoDB commit [`1ef3b31c111265d0f85f028e398acee539f17d2c`](https://github.com/neodb-social/neodb/commit/1ef3b31c111265d0f85f028e398acee539f17d2c). It reads `podcastparser`'s `total_time` in seconds, retaining only positive integers below `2**31`; missing, zero, negative, non-integer and oversized values become absent. The exact `.diff` is saved at `E:\codex-state\native-api-ui-neodb-podcast-duration-20261023\1ef3b31c111265d0f85f028e398acee539f17d2c.diff`, SHA256 `E60CD69C5E86DA36070CC97B062024632437821B61952ECC01EB1C6873CBE277`, matching the ledger.

## Native BE and FE owners

`Pleroma.Web.Federation.RssMedia.duration/1` accepts positive integer seconds through `2_147_483_647`, as well as bounded RSS clock text; it rejects absent, zero, negative, malformed, oversized and non-finite values. `RssMedia.enrich/3` adds normalized `PT...S` only when a safe audio enclosure is available, preserving playable audio when timing is unknown. The RSS and Atom parsers both pass namespaced duration and validated audio enclosures through this owner. `FederatedTarget` materializes them as ActivityStreams `Audio` objects with attachments and optional timing, updates legacy entries in place, and avoids duplicate `Create` activities.

The FE audio adapters use one positive bounded-seconds normalizer for numeric catalogue seconds, clock values and ActivityStreams `xsd:duration`. Unknown timing remains null while the audio item stays in the result. This matches the wire units produced by the BE.

## Current-source evidence

The following BE files match the refreshed capture at `E:\codex-state\unfathomably-be-qa-refresh-20261023T080721Z-r5\source`:

- `lib/pleroma/web/federated_target.ex`: `31A77702124621266DB0752D1CE8B18EAAC988F3D087A0CBC11B2779265DCBB3`
- `lib/pleroma/web/federation/rss_media.ex`: `5462A1D463782B6564393D3209FC99510172D5F115AFAD778D440EF2C804529A`
- `test/pleroma/web/federation/rss_media_test.exs`: `436E1F2728225ACDD15A13CC7A7701EE0644770B6A853AA1129516C91130DFC2`
- `test/pleroma/web/federated_target_podcast_test.exs`: `DBC2815BE4310B329D52311268F3EBC9A15D411D193DE64D96A71BD00DA619ED`

FE files inspected at current canonical hashes:

- `src/utils/media-duration.ts`: `FD93DE6E3C20C7EEFA68EC3550718F293E0B4B5C9953D06D123DDE143BD71CC2`
- `src/api/hooks/discovery/useAudioDiscovery.ts`: `67379911136090CBC50B8683413051C525EF21FA70093CFDAC41A9DA652B9E67`
- `src/api/hooks/discovery/useReceivedAudioDiscovery.ts`: `34E5ED8EFCE3DA827B02908537D628663C1BD8113B59CDDAB8E80405D2A1E1C1`
- `src/api/hooks/discovery/audio-duration.test.tsx`: `1AB4183401B7A8850B0EBB66B9D0AA18DA333980EFCE9C8AC2C4AB2368BC7C62`

The existing `native-094-qualification.json` receipt (SHA256 `96AC46E80FFE80E225562E8BA034BD6E381ED6A8221F9550C4AF73DA293D9E0A`) records 58/58 focused tests, 54 regression cases, 70 strict checks with none disabled, warning-as-error compilation and formatting. Its `federated_target.ex` and podcast-test source hashes predate the current files; the RSS media module and its test hashes still match. No current candidate-only rerun was made.

The refreshed BE suite used current captured sources and reported 12,604/12,623 passed, 19 failed, and 107 excluded on OTP 29.0 while the project pins 29.1.1. The earlier full FE capture passed 3,942 tests across 485 files and built; strict dependency validation used host Node 24.16.0 rather than the FE pin 26.12.1. No candidate-specific FE test was run here. Global BE/FE release qualification and HA deployment remain open.

BE `CHANGELOG.md` already records preserved RSS/Atom podcast enclosures and optional duration. FE `CHANGELOG.md` records readable duration display and podcast enclosure presentation. The task-level canonical `changelog.txt` synchronization remains pending. No product source, test, build artifact, or live node changed in this comparison.

## Disposition

Updated the exact ledger row to `native_podcast_materialization_existing_native_owner_comparison_closed_release_pending`. The native parser and source-item path already implement bounded seconds, playable audio, ActivityStreams timing and repeat-safe legacy refresh; global release qualification remains separate.