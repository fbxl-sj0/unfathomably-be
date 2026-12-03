# Upstream matrix patch review: GoToSocial, Friendica, and NeoDB

Date: 2026-10-24

This receipt records three current-head changes from the provider snapshot. It
does not modify the historical commit ledger or provider inventory.

## GoToSocial: ActivityStreams poll option names

Commit: `4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7`

GoToSocial now keeps poll option `name` values as text instead of formatting
them into HTML, and escapes them at its HTML template boundary. Unfathomably's
frontend already renders poll labels through React text nodes, but the backend
previously parsed option names as HTML and rejected markup-shaped strings.
ActivityStreams `name` is text, so those characters must not be parsed or
stripped on ingestion.

The backend now validates UTF-8 text without interpreting its contents. The
existing entity-decoding compatibility remains shared between Question
options and Answer votes. Regression coverage verifies markup-shaped names are
preserved by both validators. No frontend change was needed because the
current poll renderer already escapes string content.

Source: https://codeberg.org/superseriousbusiness/gotosocial/commit/4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7

## Friendica: PeerTube remote-interaction routing

Commit: `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604` (PR #16379)

Friendica avoids resolving a URL as a remote content item when it already has
either a normal Contact or an ActivityPub contact for that URL. This repairs
Friendica's account-versus-item decision in its remote follow UI. Unfathomably
does not route account follows through that Friendica page flow, so no direct
wire-protocol or backend behavior port was justified.

Source: https://github.com/friendica/friendica/pull/16379

## NeoDB: image dimensions after EXIF rewrite failure

Commit: `3cee2101a0cbef4c9b66920cf39df91519db3c87`

NeoDB accounts for an image transpose that has already changed dimensions
when a later EXIF rewrite fails. Unfathomably's media transforms use a private
working copy and atomically replace the source only after a successful codec
result, so a failed transform cannot leave partially rotated bytes paired
with stale dimensions. The failure mode is already prevented by the local
transform boundary; no duplicate patch was made.

Source: https://github.com/neodb-social/neodb/commit/3cee2101a0cbef4c9b66920cf39df91519db3c87

## Qualification

The GoToSocial-derived backend change and regression are implemented but not
qualified in this receipt. The available Windows test path stops before ExUnit
because the native `majic` dependency requires Linux headers. The dedicated
Linux compile container currently has OTP 27 / Elixir 1.18, below the BE's
current qualification toolchain. No packages were installed and no production
node was used for a build. No deployment was made.
