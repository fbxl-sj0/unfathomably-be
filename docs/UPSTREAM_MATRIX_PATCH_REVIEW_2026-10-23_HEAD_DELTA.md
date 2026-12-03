# Upstream matrix head delta, 2026-10-23

## Head refresh

- Receipt: `UPSTREAM_MATRIX_HEADS_2026-10-23T000426Z_HTTP.csv`.
- Refreshed 54 branch records: 52 exposed a commit SHA; FediGroups and
  microblog.pub remain unresolved through their public endpoints.
- Six refs differ from the 2026-10-22T205820Z receipt. Friendica
  `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604`, Lemmy
  `45b6505800a51468c2eaa535ca3b35b060c0946f`, Manyfold
  `fb51c47f09d050380f64185843f4a46764e524e0`, Mastodon
  `559688e153ce3a50b26e327bfe488743da99f3dc`, and WordPress ActivityPub
  `ff52d8db8dab4c2227b4b031ed0375f5e4073999` match exact SHAs already
  dispositioned in batches F through I. They are not counted again.

## Friendica uncached remote-item follow

- Reviewed Friendica `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604` through the
  official GitHub commit API. Its five-line change invokes the existing
  `followRemoteItem()` workflow when neither a local Contact nor an APContact
  is cached before continuing account resolution.
- The local remote-follow controller already probes direct ActivityPub status
  URLs, but sent resolved statuses to `/notice/:id`, while the FE's public
  status route is `/posts/:statusId`. When actor lookup failed, the controller
  also had no path to reuse the native-object resolver for an uncached
  PeerTube-style URL.
- Canonical BE now redirects resolved status activities to `/posts/:statusId`
  and falls back to `NativeObjectResolver` after account/status lookup failure
  for a logged-in user. The fallback accepts only `{:status, activity}`; a
  display-only native resource remains non-interactable. The resolver retains
  its URL bounds, normal fetch containment, and viewer-visibility check.
- Added a controller regression for an uncached native item resolving to a
  visible status. The focused test attempt left no retained result receipt, so
  it is not counted as passed.
- Source: <https://api.github.com/repos/Friendica/friendica/commits/7f4568c91c65fc0ac0df75a75fc9e6696c9e3604>

## Iceshrimp.NET CA-certificate Docker change

- New ref: `iceshrimp/Iceshrimp.NET@24b98730cc438e849e4749c9eac4443c39fd7505`.
  The official public commit list reports parent `6ec06d40161368f358826e81621e5398a87aa09f`
  and subject `[docker] Remove ca-certificates patches due to upstream updates`.
- The commit and patch routes returned the Forgejo sign-in page, so the patch
  body was not available for full review. No claim of patch-level review is
  made. The local BE image uses Ubuntu rather than Alpine and already installs
  `ca-certificates` in both stages with a minimum fixed package-version check;
  no equivalent removal is appropriate here.
- Source: <https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/commits?sha=dev&page=1&limit=2>

## microblog.pub retry ceiling

- The SourceHut smart-HTTP ref advertisement identifies `v2` as the default
  branch at `9c8693ea555d6363c8e56798df640489fa6b4f44`. A follow-up one-row
  receipt records that head because the original HTTP matrix query did not
  recognize the SourceHut response.
- The mirrored patch changes incoming and outgoing retry termination from
  `tries == MAX_RETRIES` to `tries >= MAX_RETRIES`, preventing a retry loop if
  the stored counter has already passed the configured ceiling.
- BE federation retry limits already use `attempt >= limit` or
  `attempt < configured_limit`; no equivalent equality bug was found, so no
  source change is needed for this commit.
- Source: <https://github.com/tsileo/microblog.pub/commit/9c8693ea555d6363c8e56798df640489fa6b4f44>

## Remaining

- The overall 54-ref refresh is not a completed matrix review. The SourceHut
  follow-up resolves microblog.pub's `v2` head; FediGroups remains the sole ref
  without a public SHA. The GoToSocial head
  `311cecaeb6e302509c847d20e21185a7ec41d28d` was reviewed from its patch. Its
  host-only comparison is adapted in BE remote-object origin checks through
  IDNA normalization while preserving stricter scheme and effective-port
  checks. A Unicode-to-punycode canonical-redirect regression was added. The
  focused fetcher suite stopped during dependency compilation because the
  Windows toolchain lacks POSIX `arpa/inet.h` required by `majic`; no tests in
  that suite ran, so the change remains unqualified. The broader rule rejecting
  every cross-host advertised `url` is not copied wholesale. ActivityStreams
  defines `url` as one or more links to representations of an object, so it is
  not necessarily its canonical identity; rejecting every cross-host `url`
  could block a valid representation. Existing fetch containment still checks
  canonical IDs and actor origin. The new focused regression has not run
  because dependency compilation failed before test execution. Hubzilla,
  Funkwhale, and historical patch-reconciliation work remain open.
- Sources: <https://codeberg.org/superseriousbusiness/gotosocial/commit/311cecaeb6e302509c847d20e21185a7ec41d28d>
  and <https://www.w3.org/TR/activitystreams-vocabulary/#dfn-url>.
- The Friendica source change and regression are implemented in canonical BE;
  qualification and synchronization remain pending.


## Follow-up after initial head-delta receipt
The FediGroups GitHub URL in the matrix returns 404. The maintainer Gitea repository page is indexed and reports master head 131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0 (Merge branch 'update-deps', 2025-06-15 17:10:49 +02:00). This does not establish a live current head or patch disposition: direct repository API/raw/commit access is intercepted by an Anubis bot challenge. See Batch M and the one-row follow-up receipt.

## Iceshrimp patch-access reconciliation (2026-10-22)

The current Iceshrimp.NET `dev` head is `24b98730cc438e849e4749c9eac4443c39fd7505`, parent `6ec06d40161368f358826e81621e5398a87aa09f`. The commit-detail HTML/API endpoint returned sign-in HTML, but the official public Contents, Git Trees, and Git Blobs endpoints exposed the exact changed objects. Comparing parent and head confirms precisely two changes: remove `RUN apk add --no-cache --no-progress ca-certificates` from the root `Dockerfile` and from `.docker/dotnet-runner-10.0.Dockerfile`. The second file's blob diff contains only that removal; the root Dockerfile contents confirm the same removal. This resolves the conflicting earlier access notes; patch-level review is complete.

Disposition is unchanged: this reverses an Alpine-specific workaround after upstream image updates. Unfathomably's canonical BE image uses Ubuntu and explicitly installs/enforces its CA package version, so there is no equivalent line to remove and no source change is warranted.

Primary-source evidence:
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/commits?sha=dev&page=1&limit=2
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/contents/Dockerfile?ref=24b98730cc438e849e4749c9eac4443c39fd7505
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/git/trees/9c9a428b372cea453387c48597649dc5cfc0b17c?recursive=true
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/git/blobs/82111ad13e74cd7e3f55acdf48cb1e6d4c6c3292
- https://iceshrimp.dev/api/v1/repos/iceshrimp/Iceshrimp.NET/git/blobs/a41a5c6102359fd1852a9e29ec26617c6bb0cac0
## FediGroups patch-access reconciliation (2026-10-22)
The earlier web/API-only access note is superseded. The official repository's normal read-only Git smart-HTTP transport exposed `master` at `131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0`; a depth-limited fetch confirmed its two parents and complete merge diff. The merge and its Elefren fork update were reviewed. They contain dependency/toolchain and Rust compatibility changes, not a portable federation behavior change. See `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_FEDIGROUPS_CURRENT_HEAD.md`.
## BookWyrm current head reviewed (2026-10-22)

- Exact `main` head: `45c86b12d3475e1a0a52ccd25d40b1973a41f367` (2026-10-21 16:46:21 UTC). Patch-level dispositions for BookWyrm PRs #4223, #4225, #4240, #4244, #4137, #4245, and #4247 are recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_BOOKWYRM_CURRENT_HEAD.md`.
- The BookWyrm ReadThrough IDOR advisory was compared with Unfathomably's book shelf API. Local writes derive ownership from the authenticated user and are user-scoped; an existing cross-user regression covers forged `user_id`. No local patch was justified.
- Book-list search/filtering and shared Series ownership have no direct equivalent in the current native book model. User-library search and first-class Series remain separate product candidates, not closed work.
- No BE/FE source, changelog, tests, build, or deployment changed. This BookWyrm review does not decrement unresolved head/reconciliation counts without the canonical receipt join.