# Misskey seven-day commit review

- Repository: `misskey-dev/misskey`, branch `develop`
- Review window: 2026-10-16 18:36:04 UTC through 2026-10-23 18:36:04 UTC
- Commits in window: 20
- Patch-level behavior reviews: 9
- Unfathomably source changes: none
- Tests run: none; this pass identified no local code change to qualify.

## Findings

| Upstream commit | Finding and disposition |
| --- | --- |
| [e60942b](https://github.com/misskey-dev/misskey/commit/e60942b3f2e3b3e96029143d0b342800bc902148) | Normalizes URL forms before prohibited/sensitive keyword checks. Existing `KeywordPolicy` normalizes NFKC, safely decodes valid percent-encoded bytes, checks Unicode forms of punycode hosts, and has reject/delist tests for encoded URL content. No duplicate patch needed. |
| [ebd9c80](https://github.com/misskey-dev/misskey/commit/ebd9c80ee3dc578cdb47a603d6dbb653db9dd4f4) | Fixes Move follower inheritance when the destination is a local Misskey account whose stored `uri` is nil. Unfathomably resolves actors by ActivityPub ID, validates `alsoKnownAs`, queues migration to a local target, and has an inbound-Move test covering opted-in and opted-out local followers. The Misskey-specific nullable-URI failure does not map to this schema. |
| [8802b29](https://github.com/misskey-dev/misskey/commit/8802b29c1336a29c39dfcdd98a1045b9bdef36e6) | Bounds streaming output and reduces per-event work. Unfathomably already enforces an 8 MiB serialized-frame ceiling, an 8 MiB pending-mailbox byte budget, and a queued-message count guard. Misskey's cached mute-set and pre-packed Antenna stream paths are implementation-specific and do not justify a second transport layer here. |
| [6deef71](https://github.com/misskey-dev/misskey/commit/6deef71938573db9f3747ad67fc44fbd83865586) | Reworks ZIP export and validates archive entry names, symlinks, and regular-file types. `Pleroma.SafeZip` already rejects traversal, platform-specific paths, control characters, unsafe entry types, and over-budget archives at the import boundary. No new archive implementation is warranted by this exporter-specific refactor. |
| [499728c](https://github.com/misskey-dev/misskey/commit/499728c0d521942758dea16c642fdf7b2d37a219) | Includes a signup race fix for a schema whose composite username/host uniqueness permits duplicate rows when host is NULL. Unfathomably instead has a unique index on local `users.nickname` and maps it through Ecto's `unique_constraint`; the underlying invariant is enforced without Misskey's advisory-lock scheme. The accompanying admin UI and role-policy fixes are Misskey API/UI-specific. |
| [bfc7446](https://github.com/misskey-dev/misskey/commit/bfc74465c1de99927cefb34a5b7a3e9dad55c595) | Prevents a Drive file flagged sensitive from being selected as an avatar or banner and improves profile image removal/update UI. Unfathomably has status-level sensitivity, not Misskey's per-Drive-file `isSensitive` profile-image model, so there is no equivalent property to enforce. |
| [76820f7](https://github.com/misskey-dev/misskey/commit/76820f73954169dbe83d6875c095e2f46b50f476) | Converts the instance description to plain text for Misskey's default HTML link preview. Unfathomably's configured instance description is already HTML-scrubbed in NodeInfo and manifest metadata; status/profile preview descriptions use the shared scrub-and-truncate helper. The Misskey `BasePage` path has no direct counterpart. |
| [3e01e6e](https://github.com/misskey-dev/misskey/commit/3e01e6ed2eb0f8726216caa62f8c4e81dee2ea35) | Enforces block state when inviting users to Misskey chat rooms and removes invitations after blocks. Unfathomably does not implement this multi-user chat-room invitation model; ordinary account blocks and direct conversations are different flows. |
| [fbd637a](https://github.com/misskey-dev/misskey/commit/fbd637afce6321294c3fcc289adad622c0722780) | Updates `sanitize-html` from 2.18.0 to 2.18.1 as a security update. That npm package is absent from both Unfathomably BE and FE dependency manifests/lockfiles, so there is no corresponding dependency to bump. |

## Remaining commits screened by subject

These were changelog-only, translation, version, dependency-maintenance, merge,
or runtime-baseline changes without a transferable behavior change identified
for the Elixir/Phoenix backend and its separate frontend:

- `2dd2e114b72dc256bdfa0ce88a8387f5cf6bd348` Update CHANGELOG.md
- `59d680126ec1a607daf7720db9c72172d3290dfe` Update CHANGELOG.md
- `2ef5eae959961f90f56fe9129e21a61a1c71f9e8` New Crowdin updates (#18036)
- `8da0de6b70db4f2d139cff0a7a710353f9147923` deps: update dependencies (#18042)
- `be48948adf7770cf243a8a4d8c4eaa37150e9418` Merge commit from fork
- `27a426c02d8b43fd5deec9f4fd9b653869ef8b35` bump minimum supported Node.js version
- `1fba5e6b353ed653cf05628a5db6ae7c20b90cdd` New Crowdin updates (#18015)
- `069d2d40a41b18dfb0cbd4c85a3f50c9fcc904ee` Update CHANGELOG.md
- `9c073e4fa513d5589e9db6d24f4f512b39b24722` Bump version to 2026.10.1-alpha.1
- `ebb88420ed0f80c66c026fc6631879e9f03b1bb0` Update CHANGELOG.md
- `70ac647faa6e131ed75bc54183c63914fc69d7e6` deps: update dependencies (#18025)

This receipt is a project-level review record only. It does not claim that this
branch head is joined to a particular SHA in the frozen 53-reference matrix
snapshot. The global joined-review count therefore remains 47/53.
