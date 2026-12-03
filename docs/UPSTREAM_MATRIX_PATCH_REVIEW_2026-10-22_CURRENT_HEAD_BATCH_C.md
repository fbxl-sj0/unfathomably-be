# Application matrix current-head follow-up

Date: 2026-10-22

This receipt records the current-head work completed after Batch B. It keeps
head discovery, subject/file inventory, source comparison, and runtime
qualification as separate evidence levels.

## WriteFreely

- Repository: `writefreely/writefreely`
- Current head: `5d1bc057e86aafb6888bf301376b46ea5e0620e7`
- Subject: `Merge commit from fork: Prevent IPv6 transition-address bypass in federation guards`
- Official patch: <https://github.com/writefreely/writefreely/commit/5d1bc057e86aafb6888bf301376b46ea5e0620e7>

The patch validates destination addresses at dial time, limits redirects, and
checks IPv4 addresses embedded in IPv6 transition forms. The canonical BE
already resolves and validates every A/AAAA answer before selecting an
address, pins the connection to that validated address, and rejects unsafe
mapped, translated, NAT64, 6to4, Teredo, and IPv4-compatible forms. Existing
`PublicAddress` tests cover these categories, including public-looking
embedded addresses in transition ranges. No new BE change is indicated by this
commit. This is a source-and-test comparison, not a fresh execution of those
tests.

## Ibis

- Repository: `Nutomic/ibis`
- Current head: `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5`
- Subject: `Move documentation into git`
- Official patch: <https://github.com/Nutomic/ibis/commit/4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5>

The complete patch changes README documentation URLs and points the article
and comment editors at the Markdown guide in the repository. It changes no
ActivityPub behavior or reusable client workflow in Unfathomably. No code
change is indicated.

## Loops

- Repository: `joinloops/loops-server`
- Current head: `6e3657f2f3452e1d242b4ca9191d7ea225250f65`
- Subject: `Bump markdown-it from 15.0.2 to 15.0.3`
- Official patch: <https://github.com/joinloops/loops-server/commit/6e3657f2f3452e1d242b4ca9191d7ea225250f65>

This is a dependency floor and lockfile update. The canonical FE `package.json`
and `yarn.lock` contain no `markdown-it` entry, so this dependency is not part
of the FE dependency graph and cannot be directly upgraded here.

## Bonfire current head and component pointers

- Repository: `bonfire-networks/bonfire-app`
- Current head: `f4ca45e269a9c73da04a7120bc77f6fdfb0b2dcc`
- Parent: `9edc28a15a20c1547c186d14d5606bd17863dbe3`
- Subject: `Automated changelog update (#2447)`
- Official patch: <https://github.com/bonfire-networks/bonfire-app/commit/f4ca45e269a9c73da04a7120bc77f6fdfb0b2dcc>

The parent diff changes only the generated changelog. Comparing added and
removed component links yields 64 net-new component commit references. All 64
were inventoried by exact repository and SHA and screened by subject, changed
paths, and diff size. This is not a full patch review of those 64 component
commits; the Bonfire head remains open until the behavior-bearing component
patches have been reviewed.

Two federation-related findings received source-level comparison:

- `bonfire-networks/activity_pub@83058896e5ec2e08982cf21ba13fcd304da26272`
  avoids sending an RFC 9530 `Content-Digest` value in the legacy RFC 3230
  `Digest` header and avoids re-processing a locally stored post when a group
  relays its Create back to its authoring server. The canonical BE's RFC 9421
  path is separate from the legacy path and does not pass the legacy digest;
  this part appears already addressed. The local group Announce path recognizes
  late Create delivery and preserves the group Announce, but duplicate-side-
  effect parity with Bonfire's explicit local-object bypass remains open for a
  focused test review. No source change is made from this comparison alone.
- `bonfire-networks/bonfire_federate_activitypub@61db7ab40b9bc1049fb180447d4ec736f16eff5c`
  adds broad group interoperability fixtures/tests and a helper for identifying
  remote followers of locally hosted groups. No direct behavioral port has
  been selected; review of the component patch set remains open.

The linked Bonfire deployment change
`bonfire-networks/bonfire-app@3b1a00992a80ba61f28f4423c0cc9911f21f364c`
separates generated PostgreSQL tuning from `postgresql.auto.conf` so its app's
`ALTER SYSTEM RESET` behavior does not erase the tuner settings. This is
specific to that deployment's database lifecycle; no equivalent application
startup reset was identified in Unfathomably, so no runtime patch is indicated.
Separate HA deployment provisioning is outside this source comparison.

## Additional identity reconciliation

- Mbin's current head remains `9597a5d3685e0e79e538a61fb0b69816da9c852a`,
  the already-reviewed reusable-layout/notification-test commit; no new diff
  was found.
- Postmarks `3437b8ee99cccd5f508f444d454540272efb368d` remains a formatting-only
  change. The adjacent double-decode concern is not introduced by that commit,
  and the canonical FE redirect helper validates a same-origin URL after one
  decode.

## Qualification and remaining work

- No product source change or deployment was made in this batch.
- The focused WAFRN poll regression added to the canonical BE remains
  unqualified: the Windows test run stops in the `:gun` dependency before
  project compilation because `uname` is unavailable. WSL and Docker are not
  available in this environment; do not count this as a test failure or pass.
- Continue the current-head inventory from the latest refreshed matrix
  snapshot. Do not count this receipt's component-reference inventory as 64
  fully reviewed commits or merge it into historical-ledger totals.

## Additional current-head review (2026-10-22)

### Gancio beta.8 component commits

- Repository head: `les/gancio` `77d593e1cd63bf3b8c6dfd3e1cad325baab2eb6f`,
  `update changelog`. Official source: <https://framagit.org/les/gancio>.
- The changelog head references 12 component commits; all 12 patches were
  retrieved through the Framagit API.
- `c16571d385950077a219ce724c8302a46d7314c7` accepts nullable/coercible
  coordinates for ActivityPub `Place` and `VirtualLocation`. The local Place
  validator uses optional float fields with numeric range validation, so no
  equivalent parsing gap surfaced.
- `537baeb29da48d1d30129f8528be79c00177afb2` suppresses edit/cancel/delete
  controls for externally imported Gancio events. The FE has event-edit
  handlers, but this pass did not establish whether remote event actions are
  already gated by ownership; keep that local UI comparison open.
- `79765258b1bd7989a701944a6c8df2b283e2c74f` computes the application actor
  URL from current settings rather than module-load constants. A matching local
  configuration-lifecycle comparison remains open.
- `39df056da13810450ef2a212ae7444ccf452dccf` corrects Sequelize association
  declarations and an association foreign key; this is ORM-specific and is not
  itself evidence of a duplicate-row race in our BE.
- `ea03156de13a74bbb8cb77c5ffa9e343a98ecc20` adds private event metadata for
  Gancio plugins/API clients. No equivalent plugin metadata feature was added.
- `3c39831f884261ae443b7fa5aeaf3f16c68ea2b1` corrects Zod defaults and
  federated-event filtering; it is framework-specific. `4d0da4a3b2e2a728fa57300da89632d8aef1ccae`
  closes Sequelize on server shutdown/hot reload. `f1ab546a407c047d8a6878a6550d04e46c35f720`
  includes public settings timestamps in the event-list cache validator and
  relaxes the incoming Location name field. These still need local cache and
  lifecycle comparison before considering a port.
- `434a29eefeeafa50372834b50d437116d90042a1` copies local event images when
  cloning events; a matching local event-clone workflow was not established.
- `3ac882881a94b13d8e762b5c4905bb16e72fc55a` defaults optional RSS arrays to
  empty arrays in Gancio's RSS template. `7fcc1713cb8ef96cc6fba714459a41817a4ee7ce`
  validates plugin setting declarations. `847d962f973ac59b95d69661df3fba283db82c48`
  resolves custom CSS/JS paths against the configured application directory.
  These are Gancio-specific surfaces; no port was selected.

### Other live heads screened

- XWiki `808ff9cc4af29b4e298eee8ee152da7c373e66f5` only prepares
  `1.7.13-SNAPSHOT` after release `1.7.12`.
- Mastodon `559688e153ce3a50b26e327bfe488743da99f3dc` makes the admin warning
  preset `action_category` non-null with a default. The BE source/test search
  found no corresponding warning-preset model, so no migration applies.
- Misskey `fbd637afce6321294c3fcc289adad622c0722780` updates its backend and
  frontend `sanitize-html` dependency from `2.18.0` to `2.18.1` and adjusts its
  pnpm minimum-release-age exception. The FE's installed dependency tree does
  not contain `sanitize-html`; no unused package was introduced. The declared
  lockfile relationship remains to be confirmed before treating this as a
  local dependency disposition.
- BookWyrm `45c86b12d3475e1a0a52ccd25d40b1973a41f367` updates translations and
  a two-line manual-merge settings template; PeerTube
  `1e499b13d1ef16d1be2b2707b3e09f750764c43f` updates locale files.
- Pixelfed `99462454d0ccecbf2e27dc8a07e56981b329daa6` converts environment
  permission strings from octal notation to integers for its PHP filesystem
  driver. No matching filesystem-mode environment setting surfaced in the BE
  upload/config search.
- WordPress ActivityPub `ff52d8db8dab4c2227b4b031ed0375f5e4073999` adds a
  placeholder and responsive alignment for its WordPress reaction block; the
  plugin-specific editor UI has no direct FE component to port.
- Manyfold `fb51c47f09d050380f64185843f4a46764e524e0` replaces a downloaded
  `--allow-untrusted` F3D package with the official Alpine package. Unfathomably
  has no F3D dependency to update.
- NeoDB `3cee2101a0cbef4c9b66920cf39df91519db3c87` prevents EXIF rewrite
  failures after in-place rotation from storing dimensions inconsistent with
  the generated thumbnail. This is a real image-integrity lesson; a matching
  local mutation/rewrite path was not verified in this pass, so no speculative
  image-pipeline change was made.
- Mobilizon's current API head is `f2590486f6ee056f01fa05412a16f9a08c65357e`
  (`chore: prepare for release`), but its exact diff was not retrieved and is
  not counted as patch-reviewed. Forgejo's Codeberg head
  `b021976fb1a87ec18543c3a5586ecfabcc1c06e7` is a Node-version bump; its exact
  patch was not retrieved and remains a head-only screen.

## Windows qualification environment

- The focused WAFRN answer/poll test was retried. Running from the canonical
  path containing spaces caused `erlang.mk` to split the working directory into
  bogus Make targets and recurse; only the test process started for this attempt
  was stopped.
- A temporary `Q:` SUBST alias removed the spaces, but the native Windows
  dependency build then stopped at `majic` because `arpa/inet.h` is unavailable.
  The WAFRN test did not execute and is neither a pass nor an application test
  failure. Use a Linux qualification environment rather than repeating this
  Windows build path.
- No product source change or deployment was made in this follow-up batch.

## Akkoma and Iceshrimp.NET current-head dispositions - 2026-10-22

- Akkoma `AkkomaGang/akkoma@a69f0b9e328dd6c12bf4a308892041035408d03a` changes only `.woodpecker/publish.yml`: it removes the Debian Bullseye release/build variant while retaining Bookworm and Ubuntu Jammy artifacts. No runtime or federation behavior is involved; no product-code port is warranted.
- Iceshrimp.NET `iceshrimp/Iceshrimp.NET@6ec06d40161368f358826e81621e5398a87aa09f` adds `apk add ca-certificates` to its Alpine runtime image. The matching concern is already addressed in Unfathomably's Ubuntu BE image: both build and runtime stages install CA certificates and enforce the configured minimum package version in `Dockerfile`. No source change is warranted.
- These are exact head/diff dispositions, not a refreshed overall completion count. No product source, changelog, build artifact, or live node changed in this review slice.