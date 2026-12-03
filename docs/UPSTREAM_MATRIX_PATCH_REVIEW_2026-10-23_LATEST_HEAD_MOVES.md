# Upstream matrix latest-head moves

Source inventory: `UPSTREAM_MATRIX_HEADS_2026-10-23T000426Z_HTTP.csv`.
Compared each row's `PreviousHeadSha` with `HeadSha`; this report covers the
six refs that advanced in that inventory. It is a delta report, not closure of
the full matrix audit.

## Friendica

Commit: `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604`,
`Merge pull request #16379 from annando/peertube-interaction`.

The change probes a submitted URL as a remote item when no known contact or
APContact exists. The BE's remote-follow route already fetches status URLs and
redirects resolved activities to the local post route, with
`NativeObjectResolver` as the fallback. Automatically following the status
author is deliberately not added: resolving a post and subscribing to its
author are different user actions.

## Lemmy

Commit: `45b6505800a51468c2eaa535ca3b35b060c0946f`,
`Hide unpublished scheduled posts from profile content, post fetch and user RSS (#6696)`.

Lemmy adds owner-aware filtering to post/comment views and unauthenticated
ActivityPub fetches. Unfathomably stores scheduled drafts as
`scheduled_activities` rows containing request parameters; the scheduled worker
creates the public activity only when the deadline is due. Added a regression
test that schedules a draft and confirms the owner's published-activity count
does not change. No production filtering change was needed because unpublished
posts are not materialized as ActivityPub objects.

## Manyfold

Commit: `fb51c47f09d050380f64185843f4a46764e524e0`,
`Merge pull request #7400 from manyfold3d/f3d-official`.

The merge installs the official F3D Alpine package and removes a custom APK
download from the Manyfold container build. Unfathomably does not build or ship
F3D, so this packaging change has no safe product-code port.

## Mastodon

Commit: `559688e153ce3a50b26e327bfe488743da99f3dc`, `add migration (#41264)`.

The migration/schema change gives Mastodon's account warning preset
`action_category` a non-null `all_actions` default and removes a redundant
backfill. Unfathomably has no matching warning-preset model or column; no schema
change is applicable.

## WordPress ActivityPub

Commit: `ff52d8db8dab4c2227b4b031ed0375f5e4073999`,
`Show a placeholder for reactions without an action and align the buttons (#3935)`.

The change improves the WordPress Fediverse Reactions block by reserving a
label slot for reaction types without an available action. The FE has no
equivalent reactions block; its post action controls are a separate UI. This is
not a direct component port and no speculative action-bar redesign was made.

## Iceshrimp.NET

Commit: `24b98730cc438e849e4749c9eac4443c39fd7505`,
`[docker] Remove ca-certificates patches due to upstream updates`.

Compared the commit tree with previous head
`6ec06d40161368f358826e81621e5398a87aa09f`. The exact diff removes the
explicit `apk add ca-certificates` line from the .NET 10 Alpine runner image
and final image. This is Alpine/.NET image-specific packaging and does not
justify changing Unfathomably's Ubuntu 22.04 CA remediation pin. No port.

## Changes in this review

- Added `test "scheduled drafts stay outside published ActivityPub storage until their deadline"` to `test/pleroma/web/mastodon_api/controllers/scheduled_operation_boundary_test.exs`.
- Recorded the test-only security regression guard in `CHANGELOG.md`.
- No FE change or live deployment was made.
- Tests were not run in this review step.

## Primary commit references

- Friendica: https://github.com/friendica/friendica/commit/7f4568c91c65fc0ac0df75a75fc9e6696c9e3604
- Lemmy: https://github.com/LemmyNet/lemmy/commit/45b6505800a51468c2eaa535ca3b35b060c0946f
- Manyfold: https://github.com/manyfold3d/manyfold/commit/fb51c47f09d050380f64185843f4a46764e524e0
- Mastodon: https://github.com/mastodon/mastodon/commit/559688e153ce3a50b26e327bfe488743da99f3dc
- WordPress ActivityPub: https://github.com/Automattic/wordpress-activitypub/commit/ff52d8db8dab4c2227b4b031ed0375f5e4073999
- Iceshrimp.NET: https://iceshrimp.dev/iceshrimp/Iceshrimp.NET/commit/24b98730cc438e849e4749c9eac4443c39fd7505
