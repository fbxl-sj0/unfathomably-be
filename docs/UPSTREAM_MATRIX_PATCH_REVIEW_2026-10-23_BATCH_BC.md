# Upstream patch review - Batch BC

Date: 2026-10-23
Scope: Ghost ActivityPub commit `7291ab1bbaef427fcedc6c8c77434ca9396d414e`.

## Upstream change

The primary patch restricts an ActivityPub `Update` of an actor profile to the same exact actor identifier. This protects against accepting a same-host profile with a different identity while retaining ordinary updates to content owned by that actor. The reviewed primary diff SHA256 is `88622aa5d0fde819f152e6e4de6cab9596dc2dd50067502ec93ae95fdc1a41fb`.

## Current source assessment

The current source centralizes actor-profile classification for `UpdateValidator` and `SideEffects`; the mutation boundary also checks ownership. The current regressions cover recognized Pleroma actor types, type arrays, specialized actor and content classification, persisted partial Library actors, and preservation of owned Note, Article, and Event updates.

| File | SHA256 |
| --- | --- |
| `lib/pleroma/web/activity_pub/actor_profile.ex` | `5f012b9b4441dd8c8bbdc3336b404e1459f32ada3fa3c623272dd5c669c98170` |
| `lib/pleroma/web/activity_pub/object_validators/update_validator.ex` | `057a9bedc3efff6d96a1131198f16ccfcab76ed3fa84c468095edf450ca9f9d1` |
| `lib/pleroma/web/activity_pub/side_effects.ex` | `b5fd71eee72f5bf137b4b332f9d72e3afb07fbd8ea6ec00220f8781596229797` |
| `test/pleroma/web/activity_pub/actor_profile_update_test.exs` | `502bc437269ec6735de0cff662a5437d688c85600d2f28bf4d84061bb263fa39` |
| `test/pleroma/web/activity_pub/object_validators/update_actor_identity_test.exs` | `aafe8e545ab153a936a8af5cf8cd10a7f0adc7a4989602b292deefda252c7061` |

## Qualification

Formatting passed. The focused test command exited 0 and reported 83 passing tests. The output then shows an empty `0 tests` autorun: `test/test_helper.exs` documents that the structured test run already calls `ExUnit.run/0`, so the default exit-time autorun repeats with no tests when `UNFATHOMABLY_QUALIFICATION_REPORT` is unset. The empty second summary does not replace the first run's result.

The isolated source archive SHA256 is `e4781b21629d50887f8511d2bc600f657edbacac5efb3146568888191e30cb62`; manifest SHA256 is `b9c8bdc2c99ccc2fd6742f696d4f947ef7b406f7f4fff75ea59b340e7edb1465`. The current two-file NeoDB delta was applied as overlay SHA256 `3c58077a1140484bfe7b1fed4219b316543d1943e5b8aa74051011aa438f29b1`, with receipt SHA256 `859cee4913cc1f2fa4232b90e918ad7277bae98ccf33b6383c143c39bf574d56`. The selected shared group-cursor test is included in the captured source at SHA256 `32272920aa48f98169279c136f18cd2710f54b4862304b0e5f1bd1158a378d8d`.

The runner used PostgreSQL 16, one CPU, OTP 29.0.3, and Elixir/Mix 1.20.1. The project pins OTP 29.1.1. This is scoped current-source evidence; global BE release qualification, cross-node HA, and deployment remain pending. Receipt SHA256: `ab918ef9d5fbb3af3f77da5701da71139fd5b64f055d82680a37f6598eee6dcf`.