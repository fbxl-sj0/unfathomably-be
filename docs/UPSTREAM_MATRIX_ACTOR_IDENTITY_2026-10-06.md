# NeoDB actor identity comparison

## Scope

The native comparison covers NeoDB commit
`3a3a07c5c918d4ba0cb64d2ced935e09e0b88235`, which makes social actor
handles visible in timelines and notifications. A reviewer is a social actor,
not a catalogue's author, director, performer or other credited creator.

Status-backed Worlds entries already render the ordinary post account header.
This batch preserves that path. It repairs the two native consumers that hid
identity behind a display name: notification banners and cached NeoDB fallback
review/collection bylines.

## Implementation

- Notification banners keep their existing sentence, grouping and profile route,
  with a secondary human-facing account address. Nostr, ATProto and diaspora
  mirrors show the native address, not their synthetic routing handle. Poll,
  reminder and name-grant messages do not imply an action by a social actor.
- NeoDB discovery carries the cached account handle alongside the display name
  in its existing batched user query. Collection ownership follows the collection
  actor rather than its delivering account. Unknown actors get no guessed handle
  or synchronous remote request. Blank cached display names fall back to the acct.
- The companion decoder accepts an absent field for older backends and rejects
  malformed, control-character-bearing or overlong handles without dropping the
  underlying review. Credits remain separate from the social byline.
- Existing collection helpers were simplified for strict Credo, without lowering
  complexity limits, changing the remote-host allowlist or disabling checks.

## Additional native comparisons

NeoDB `368631acedba6ad631fde15a2089973105f22a7a` fixes floated card actions
that narrowed a whole text grid. The native cultural panel has no such floated
action/grid: participation controls and card links use independent wrapping
action rows. The upstream absolute-position workaround is not applicable.

NeoDB `40bd723fd35e9424d9e9165e6e61be9b88a7f9ef` removes generated default
collection-cover regions. Native collection discovery does not synthesize a
cover or expose NeoDB's `collection/default.svg` fallback. The decoder returns
null for an absent cover and the panel only creates an image when a usable cover
is supplied. There is no unconditional cover column to remove.

## Evidence and qualification boundaries

Frozen owner hashes, original-code tests, final results and strict-check exits
are recorded under checkpoint `native-api-ui-099` in the durable state directory.
The new frontend banner tests exercise real notification normalization and
selectors while stubbing post bodies; they are not a full post-renderer or
browser-layout audit. The panel tests stub transport and hydration, not the
review panel. Backend tests use the existing private, network-isolated QA tree.

Scoped qualification does not establish whole-project type, security,
dependency, matrix, HA deployment or ten-minute browser-soak success. Those
release gates remain open. The two retained legacy renderer warning signals from
checkpoint 097 are not suppressed or claimed resolved by this identity batch.

## Hardware budget

Six exact changed-file preimages total 691,594 bytes, including both changelogs.
The backend overlay is approximately 58 KB. Qualification reuses the existing
deps/build tree and isolated PostgreSQL installation; no new full source, build,
database or media backup was created. Owned staging cleanup remains pending after
the earlier tool-policy rejection; this batch does not claim successful deletion.

<!-- end of UPSTREAM_MATRIX_ACTOR_IDENTITY_2026-10-06.md -->
