<!--
  Project: Unfathomably upstream maintenance
  File: UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md
  Purpose: Track the next commit review after the October matrix.
  Responsibilities: Pin source ranges and record local adoption and qualification.
  This file does not replace the historical matrix or the operational release log.
-->

# Upstream matrix follow-up, 2026-11-23

The October 24 provider census supplies the starting refs for nine repositories.
Mastodon and Pleroma resume from the November 23 audit. Each interval starts
after the saved ref and includes the checked head.

| Project | Start | End | Commits |
| --- | --- | --- | ---: |
| Bonfire | `0918164c1d1c` | `1a32556830b8` | 196 |
| BookWyrm | `3277c68e76d4` | `8e3cb8ac7c88` | 109 |
| Discourse core (excluded) | `568a006ad8f5` | `b8d754c85e82` | 877 |
| Discourse ActivityPub | `d89d1b0131bb` | `bc08202aa94c` | 3 |
| Fedify | `4648c04e91cb` | `14c2c26aac3f` | 499 |
| Gancio | `77d593e1cd63` | `d2bde631bcdd` | 118 |
| Mbin | `9597a5d3685e` | `916bba8b4934` | 14 |
| NodeBB | `7e51e555d0a4` | `02180152d892` | 62 |
| Pixelfed | `99462454d0cc` | `0c5f3e2d3851` | 346 |
| Mastodon | `9bd703117f99` | `fe9d1508663a` | 35 |
| Pleroma | `8b548c7cb000` | `8b548c7cb000` | 0 |

## Active review scope, confirmed 2026-11-24

As reconfirmed on 2026-11-24, do not review Discourse core changes outside
ActivityPub. Discourse core is excluded because its non-ActivityPub changes do
not apply here. The 877-entry core interval is retained as collection provenance
only; it contributes zero commits to the review scope. The three Discourse
ActivityPub commits remain in scope. The interval table above is the latest
follow-up slice. The cumulative scope below carries
the saved prior Mastodon and Pleroma cohorts: 35 Mastodon commits are in the
latest slice within a cumulative 417-commit scope; Pleroma has 0 new commits
in the latest slice within a cumulative 217-commit scope. The originally saved
current-slice TSVs contain 1,377 entries; this five-commit Mastodon head
extension brings the active scope to 1,981. The cumulative table includes the
prior 599 Mastodon and Pleroma commits. Review counts are lower bounds based on matched
receipts:

| Project | In-scope commits | Reviewed with a documented comparison | Implemented upstream commits | Without a matched review receipt |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 20 | 8 | 479 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 417 | 60 | 1 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 59 | 25 | 158 |
| **Total** | **1,981** | **355** | **44** | **1,626** |

“Reviewed” counts commits with a documented patch comparison or explicit
disposition, not path-only screening. Counts are lower bounds based on
matched receipts; “without a matched review receipt” is not proof that a
commit was never examined. Implemented counts identify upstream commits that
prompted native changes; they do not count native commits or deployments.
Historical October audit coverage remains separate.

By implementation yield, Pleroma currently leads with 25 adaptations from 59
reviewed commits (42.4%). Fedify follows at 8 of 20 (40.0%), then Discourse
ActivityPub at 1 of 3 (33.3%), Mbin at 3 of 14 (21.4%), Gancio at 6 of 38
(15.8%), and Mastodon at 1 of 60 (1.7%). Pleroma also has the largest absolute
number of native adaptations. These ratios describe the reviewed cohorts and
will move as the remaining commits are examined.

The 2,254 commit subjects and full SHAs are saved under
`rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123`. Patch review
is in progress.

The `changed-path-review.tsv` index was joined against every recorded SHA.
For merges, paths are relative to the first parent. The screen found 1,907
source or mixed changes, 111 test-only changes, 100 lockfile-only changes,
41 release-note changes, 40 GitHub automation-only changes, 36 localization
changes, and 19 empty tree deltas. These are path classifications. Source and
mixed rows still need applicability review, and non-runtime rows can still
carry relevant tests, tooling changes, or dependency resolutions.

## Adaptations

- [Pleroma's in-flight retry fix](https://git.pleroma.social/pleroma/pleroma/pulls/8066)
  uses a Cachex claim. Native requests already use a scoped lock that
  stays held through response handling. The native adaptation respects
  the controller's replay opt-out and the HTTP `no-store` directive.
  OAuth cache entries are bound to the authenticated credential and
  scopes. The existing lock covers both cacheable responses and responses
  excluded from replay. Connected peers now also receive bounded
  successful OAuth-authenticated status responses before lock release.
  A peer keeps its first cached response if an RPC arrives late.
  The transfer uses one bounded round and includes no database storage.
  Replay requires that a node received the response while connected.

- The account-search part of [Pleroma #8040](https://git.pleroma.social/pleroma/pleroma/pulls/8040)
  requires every word prefix. Native search now uses that rule for plain
  names and phrases. Mixed punctuation, handle and hashtag inputs retain
  their existing matching rules, including the combined `2hu #private`
  regression. The native database still applies its existing trigram rank,
  eligibility filters and federation and Nostr discovery hints.
  The replica had an estimated 948,777 users. The prefix scan for
  `John Smith` found 2,531 active, visible candidates with either prefix
  and 17 with both. The indexed all-word probe took about 9 ms. A longer
  phrase produced zero all-word candidates in 128 ms, while the OR scan
  exceeded the 2.5-second probe limit. Those are candidate scans, separate
  from complete application latency.
  Conventional profile URLs can also find an already stored handle when
  the reference has no exact actor or profile URI match. Account ranking
  uses stored accounts and fresh verified aliases. Explicit resolution
  still uses the existing federation resolver.

- [Pleroma's status search proposal](https://git.pleroma.social/pleroma/pleroma/pulls/8040)
  prompted a replica plan check. The `content:` path uses the live English
  text expression while RUM owns the legacy `objects_fts` name. Its plan
  scanned both large tables and the sample hit 1.5 seconds without finishing.
  The native migration preserves the original text expression and ranking.
  It adds a concurrent GIN index when an equivalent one is missing and
  leaves the RUM and summary indexes in place. A separate disposable run
  checked reuse, creation and rollback. The production index builds online
  before the application migration records it.
  The first plan after the build used GIN for objects and still scanned the
  activity table. With indexed joins, the same query returned a full page
  in 473 ms. The backend now tries that plan for up to 1.5 seconds on English
  `content:` searches on the hybrid schema. The probe keeps the caller's
  tighter timeout, rolls back its temporary settings, and falls back to the
  ordinary query if cancelled. The ranking expression and filters stay the same.

- [Pleroma's responsive image previews](https://git.pleroma.social/pleroma/pleroma/pulls/7997)
  now use the native media proxy's sandboxed JPEG and PNG resize paths.
  The server advertises up to three sizes for proxied images with known
  dimensions. It reuses the original signed preview path and accepts only
  the configured size values. Preview cache entries vary by size. Animated
  PNG and WebP continue through the original signed proxy. The gallery uses
  same-proxy candidates, keeps the original link, and retries its ordinary
  image source when a responsive load fails.
  Sized requests fetch the verified public source through the guarded media
  pool. The live HA listener is on a private address, which the pool rejects
  when used as an intermediate HTTP destination.

  The AVIF follow-up adds an opt-in for JPEG previews up to 960 pixels.
  It uses the existing sandbox to give the distribution FFmpeg a seekable
  output in private scratch. Negotiation checks an explicit `image/avif`
  media range and its quality, sends `Vary: Accept`, and keeps the normal
  and negotiated cache entries separate. A quarter of the processing
  window is reserved for JPEG fallback. The 1,600-pixel size stays on the
  normal path under the existing two-second preview budget.

- [Pleroma's session activity series](https://git.pleroma.social/pleroma/pleroma/pulls/8061)
  adds last-use tracking for OAuth sessions. Native authentication already
  reads current account and token state together. It skips the update for a
  recently used token and checks the cutoff atomically in PostgreSQL when
  the timestamp is missing or stale. This allows two nodes to share the
  one-hour refresh interval. Session history exposes an optional UTC date,
  which the native Sessions screen displays when available. The nullable
  migration leaves existing sessions readable by either release.

- [Pleroma's oEmbed series](https://git.pleroma.social/pleroma/pleroma/pulls/8067)
  fixes JSON response handling, applies the page URL policy to discovered
  endpoints, and handles YouTube links through the provider's oEmbed service.
  Native code now uses the same URL policy for page and discovery requests
  and keeps the bounded public HTTP fetch. The JSON parser retains support
  for older responses with no type or an HTML label. Direct lookup runs only
  with the oEmbed parser enabled and sends a canonical video URL to YouTube.
  A failed lookup falls back to page metadata. The existing native card
  builder already selects provider thumbnails and photo URLs.

- [Mastodon's tag cursor change](https://github.com/mastodon/mastodon/commit/cd72a2faf88675483f306c6445a13b4a5068f196)
  prompted an indexed public hashtag plan comparison. Native tag
  membership now uses a correlated existence predicate, so pagination
  stays on activity IDs and does not require a distinct object-ID set.
  The shared migration record supplies readiness to both application
  nodes in `auto` mode. Explicit settings still take precedence.
  The persisted migration was complete and unlocked, but the globally
  registered migration worker had enabled only its own node.
- [Pleroma's Home timeline change](https://git.pleroma.social/pleroma/pleroma/pulls/7994)
  prompted an exact bounded query for native Home timelines with at
  least 512 recipient addresses and no followed hashtags. The candidate
  window carries the normal activity fields through the existing
  visibility and preload query and evaluates address membership per row.
  It uses the same cursor and ordering as the requested page. An
  underfilled or timed-out window falls back to the complete query. The
  live default for `gin_fuzzy_search_limit` was already zero.
- [Pleroma's token management scopes](https://git.pleroma.social/pleroma/pleroma/pulls/8013)
  prompted separate native OAuth permissions for listing and revoking
  active sessions. Listing requires `read:security` and both single and
  bulk revocation require `write:security`. Parent scopes still apply.
  The deployed frontend already requests those parent scopes for normal
  browser sessions. Narrow tokens receive HTTP 403 for operations outside
  their grants. A preflight snapshot of 408 unexpired user tokens found
  one without the list permission and three without revoke permission.
- [Pleroma's SMTP TLS change](https://git.pleroma.social/pleroma/pleroma/pulls/8054)
  prompted native certificate handling for the Swoosh SMTP adapter. Both
  implicit TLS and STARTTLS use the same filtered CA trust and
  certificate key checks already used by Mua. STARTTLS supplies the
  configured relay name during socket upgrade or verifies its IP address
  against the peer certificate. Plaintext and opportunistic TLS
  configurations retain their connection policy.
- [Pleroma's MastoAPI Link attachment filter](https://git.pleroma.social/pleroma/pleroma/pulls/8072)
  exposed that the native status serializer dropped every ActivityPub Link
  with a web URL before the attachment renderer could inspect its MIME type.
  It now keeps explicitly typed image, audio and video links, including
  nested `mimeType` and top-level `href` forms. Plain links continue through
  the existing preview-card path. The isolated Linux regression run passed
  both the typed-link and plain-link-card cases; the scoped formatter and
  warnings-as-errors compile also passed. The backend overlay is live on
  social-b (PID 1262835) and social-a (PID 1662594). Both nodes passed the
  production compile and runtime check, matched the filtered 1,857-path
  deployable-source manifest, and returned ready with two connected nodes and
  replicated media. Their scoped rollback archives verify. The writer remains
  primary, the social-b replica is streaming, and its slot is active. No
  migration or user-visible write was part of this release. The FE schema and
  normalizer already accept image, audio and video attachments, so no FE source
  change or rebuild was needed; status and profile HTML reads passed on both
  nodes.
- [Pleroma #8021](https://git.pleroma.social/pleroma/pulls/8021), merge
  `c2bdfb6a34756383112618f001f647f0fd3a935c`, combines the active
  SimplePolicy accept/reject lists with outbound delivery filtering, authorized
  signed fetches, and a policy recheck immediately before queued deliveries.
  The native adaptation keeps its local rejection and quarantine behavior and
  skips the queued recheck when the stored activity is already absent. Linux
  qualification passed the eight-file format check, `mix compile
  --warnings-as-errors`, and four focused test files (116 tests passed). The
  first isolated test attempt used the database container ID as its DNS name;
  the corrected run used the stable container name and passed. Production
  rollout to social-b then social-a completed; see the closeout below.
- [Mbin's OAuth client upgrade](https://github.com/MbinOrg/mbin/commit/ec033d140c82630580c7cffd85fa6688a134e68d)
  prompted digest storage for newly issued OAuth client secrets. Native
  public registration, admin registration, and the CLI return the issued
  credential once. Later application responses omit it for digest-backed
  apps. The token endpoint accepts the issued secret via form or HTTP
  Basic authentication. Existing app credentials keep working. The
  encoded digest fits the existing column. Native browser authorization
  continues to use the authorization-code flow.
- [Discourse's push delivery bounds](https://github.com/discourse/discourse/pull/45702)
  prompted a 20-subscription ceiling for native account registration and
  fanout. Registration checks capacity under the PostgreSQL account row
  lock, so concurrent requests on either application node share the limit.
  Existing subscriptions can still be replaced or removed. The delivery
  query limits legacy accounts to the 20 newest registration IDs before
  loading tokens. The production maximum was 20 at preflight, so this
  ceiling keeps every current subscription eligible for selection. Native
  delivery already runs separate, time-limited jobs for each subscription,
  so it keeps that worker model.
- [Gancio's event media export](https://framagit.org/les/gancio/-/commit/55516473b711591b9a5e8a834c1e62a111bad752)
  prompted native calendar downloads to include the event's image links as
  [iCalendar attachments](https://www.rfc-editor.org/rfc/rfc5545.html#section-3.8.1.1).
  The encoder deduplicates and bounds the links, retains configured upload
  URLs, and signs remote image links through the enabled media proxy. The
  encoder does not fetch the media. Its remote links are omitted when that
  proxy is disabled. The isolated calendar, event controller, and discovery
  suites passed 47 tests.
- Gancio's dependency refresh also prompted a targeted native frontend
  update to [DOMPurify 3.4.18](https://github.com/cure53/DOMPurify/releases/tag/3.4.18).
  Only the existing DOMPurify resolution changed. Node 26.12.1 and Yarn
  4.18.1 passed immutable install, 52 focused rendering and normalization
  tests, TypeScript, and the production build.
- The same refresh identified [Vite 8.3.8](https://github.com/vitejs/vite/releases/tag/v8.3.8)
  and the fixed [brace expansion branches](https://github.com/juliangruber/brace-expansion/security/advisories/GHSA-6jwq-xf8q-xcwh).
  The native lock now resolves Vite 8.3.8 and brace expansion 1.1.22,
  2.1.8, and 5.0.13. The previous 5.x override used a stale selector.
  The updated selector pins the range actually used by the lock.
  The immutable install, production build, TypeScript, and 76 focused
  frontend tests passed. The new artifact differs from its predecessor in
  the embedded asset source content of 117 source maps. JavaScript,
  stylesheets, entry HTML, and the service worker match byte for byte.
- [Mbin's instance block changes](https://github.com/MbinOrg/mbin/commit/883174000bcadc979e1579e8c748b92a7158c843)
  prompted a local-host guard at the account state boundary. The body and
  legacy query forms of the Mastodon API now return HTTP 422 for a block of
  the local host or a wildcard covering it. Existing entries can still be
  removed using their stored spelling.
- [Discourse ActivityPub #345](https://github.com/discourse/discourse-activity-pub/pull/345)
  prompted an explicit remote-author requirement in the shared inbox
  processor. Both standard and recovered deliveries resolve the author
  before entering the ActivityPub side effects path. A local author fails
  the origin boundary and ends the job. Ordinary local publication continues
  through CommonAPI. The final Linux run passed 242 controller, receiver,
  signature-recovery, forwarding, and identity tests.
- [Gancio's redirect header fix](https://framagit.org/les/gancio/-/commit/d6c6f616cb80c2b520465dd37b8adf7b9a6419ec)
  prompted the native general HTTP client to discard the original signature,
  signature input, and digests before following a cross-origin redirect.
  Existing normalized same-origin authentication is preserved. The separate
  federation document path already discards stale request signatures and
  invokes its configured signer for the redirect target.
  The isolated Linux HTTP, remote document, object fetcher, and publisher
  suites passed 145 tests. The HTTP regression checks host, port, and scheme
  changes and verifies that the first request retains its headers.
- [Pleroma #8022](https://git.pleroma.social/pleroma/pleroma/pulls/8022),
  opened in the previous audit, prompted a local visibility check immediately
  before persisting or streaming a mention notification. It checks the
  stored status and its envelope through the same policy as the status API.
  Recipient discovery still serves the federation publisher.
- [Discourse #46688](https://github.com/discourse/discourse/pull/46688)
  prompted a numeric comparison at the database conflict row for notification
  markers. Both the client endpoint and automatic notification insertion
  use it. Results return the surviving marker even when a stale update loses.
- [Discourse #46687](https://github.com/discourse/discourse/pull/46687) and
  [#46686](https://github.com/discourse/discourse/pull/46686) prompted explicit
  single-versus-bulk read selection and commit-aligned publication. The
  Pleroma read endpoint rejects requests containing both fields and validates
  cursors against the same bigint range as timeline markers. Both bulk marker
  writers use the same after-commit notification stream key.
  The notification, marker, and repository stream suites passed 143 tests with
  two excluded, including a rollback followed by a successful owning commit.
  A separate five-test endpoint run verified the decimal-string cursor the
  frontend sends.

The isolated Linux qualification verified the four changed source and test
files and the dependency lock by SHA-256. Warnings-as-errors compilation
passed, and the five selected marker, notification, and CommonAPI test files
reported 185 passed and two excluded. The first combined run exposed a
blank cursor from the automatic path. The tested comparison treats it as
absent before casting.

- [Gancio's iCalendar category import](https://framagit.org/les/gancio/-/commit/f07a66d33b1daede684be0b7551cb6b15b2d0dc6)
  prompted the matching export behavior here. Event downloads carry their
  stored hashtags as RFC 5545 `CATEGORIES`, with each label escaped before
  joining and the category payload bounded.
  The native discovery card and event detail controls now download that same
  server document. The frontend accepts calendar text and older JSON-string
  responses and preserves the original calendar line endings.
  The frontend passed 32 focused tests, scoped ESLint, locale regeneration
  verification, and the repository TypeScript check.
- [Gancio's event-status update](https://framagit.org/les/gancio/-/commit/df6d5bf733981452739011c6faab526bc16290d0)
  prompted persistence of explicit event lifecycle changes in the ordinary
  ActivityPub Update path. Edits that omit status retain the previous state.
  Calendar exports read the updated lifecycle, and the reminder worker
  checks current Event status when scheduling and again when a queued job
  executes.
  The final Linux run passed 126 tests. Its end-to-end regression accepts a
  federated cancellation and a later title edit, downloads the resulting
  calendar, and runs the previously persisted reminder job. It checks that
  the calendar remains cancelled and that the reminder is suppressed.
  The follow-up exposes a normalized lifecycle in status details, including
  moved-online and tentative states, and renders it even when a date is
  missing. Discovery, reminders, calendars, and text projections share the
  organizer-status parser. Legacy calendar status is used when the newer field
  is absent. Text-only consumers receive a readable status line.
  The direct Gancio discovery adapter also carries the normalized organizer
  status through to the existing frontend card. Older responses without
  status use the shared schedule calculation.
  The status, event, and text projection suites passed 209 Linux tests.
  The frontend passed 42 focused tests, scoped lint, locale verification,
  and the repository TypeScript check.
- [Fedify's fanout replay fix](https://github.com/fedify-dev/fedify/commit/d9b08f8e59cde0e724c2d72680af078e509ee927)
  prompted preservation of queued documents containing a proof or legacy
  signature on the activity or embedded object. Destination-specific rewrites,
  relay cleanup, and generated Funkwhale companions are skipped for those
  documents. Delivery authorization and terminal peer policy still apply.
  The Linux publisher, worker, and forwarding suites passed 97 tests. The
  outbound HTTP fixture checks byte equality for activity proofs, embedded
  object proof lists, and legacy signatures. It also checks that unsigned
  Funkwhale updates still produce the expected compatibility documents.

The next isolated Linux run checked the calendar encoder, event API, and
status context tests. Formatting and warnings-as-errors compilation passed,
followed by 177 passing tests. The first status-only run caught an incorrect
follow return pattern in the new regression fixture. The fixture was corrected
before the combined run.

- [Gancio's event detail access change](https://framagit.org/les/gancio/-/commit/6d903cf4e955cd8b3edf76533d862e4633f87e33)
  prompted a check of native public discovery. The search previously required
  the Event object's Public audience. It now also requires Public on the
  matching Create activity before applying limits and offsets.
- [Mbin's Markdown renderer change](https://github.com/MbinOrg/mbin/commit/736fd39fe9cd59f5d51636d25e1857d88ddbd0bd)
  prompted review of the two direct frontend HTML renderers. The status-edit
  normalizer and group schema already sanitize formatted HTML on ingestion.
  Group creation confirmation now uses a `div` so that the sanitized paragraphs
  and lists have a valid container.
- [Fedify's actor handle deadline](https://github.com/fedify-dev/fedify/commit/5cb66bb8ff1431e53a842d2dc51335cfd71fd611)
  prompted one deadline across native WebFinger resolution. The owned lookup
  includes host-meta, discovery, and delegated verification, with a default
  limit of ten seconds. The lookup already uses one subject and ignores JRD
  aliases, so it needs no candidate iteration cap.
  The Linux run covering WebFinger, signatures, bounded lookups, and
  ActivityPub passed 225 tests with one excluded. The test starts both the
  origin request and the delegated request and verifies that their combined
  time is bounded by the original deadline.

Event discovery and event controller qualification passed 27 Linux tests,
including the tagged event and private Create regressions. The frontend
passed nine tests covering group creation, Markup and status-edit normalization.
Scoped ESLint and the frontend TypeScript check passed.

## Production verification

The `uf-upstream-20261123-followup` rollout applied the 15-path canonical
backend delta on social-b and then social-a. Both nodes compiled with
warnings treated as errors and verified the running code for all 15 affected
modules. The combined Linux qualification passed 667 tests with one
excluded. There were no database migrations. Both nodes matched the exact
451-entry migration inventory, and the writer's standby slot was active with
zero replay lag at verification.

The canonical frontend passed 54 focused tests, the locale check, and
TypeScript on Node 26.12.1 with Yarn 4.18.1. Both nodes served the same
1,983-file build. The entry point is `/packs/index-CvJcI3sR.js`.
Direct and public HTTP checks verified the entry assets, service worker,
and the event and group chunks. Both nodes returned ready with healthy media,
database, and cluster checks. The rollout retained verified rollback archives
on each host.

The later `uf-upstream-20261123-inbox-author` rollout deployed the shared
author check from Discourse ActivityPub #345, again on social-b before
social-a. Both nodes matched the backend source manifest and running
Federator fingerprint. The previous frontend artifact passed direct and
public checks. Both nodes were ready and undrained, and the 451-entry
migration inventory and streaming replication passed verification.

The `uf-upstream-20261123-domain-block` rollout applied Mbin's local-host
block guard on social-b and then social-a. The isolated account, ActivityPub,
and API run passed 362 tests with one excluded. Both production nodes
loaded the same three changed modules, matched the existing frontend
artifact, and returned ready. The schema inventory was unchanged and
streaming replication caught up after the rollout.

The `uf-upstream-20261123-calendar-media` rollout deployed calendar image
links on social-b and then social-a. Both nodes matched the loaded calendar
module, the backend source manifest, and the previous frontend artifact.
Both nodes were ready and streaming PostgreSQL replication had zero
sampled lag. No migrations were needed.

The frontend-only `uf-upstream-20261123-sanitizer` rollout installed the
DOMPurify update on social-b and then social-a. The same 1,983-file artifact,
including the chunk with DOMPurify 3.4.18, matched both nodes and public
HTTP checks. Both nodes retained their running backend processes and
verified static rollback archives.

The frontend-only `uf-upstream-20261123-toolchain` rollout installed the
Vite and brace expansion build on social-b and then social-a. Both nodes
matched the complete 1,983-file artifact and served a changed source map
directly and through the public site. The backend processes stayed running
through both activations.

The backend-only `uf-upstream-20261123-push-capacity-r2` rollout deployed
the Web Push subscription ceiling on social-b and then social-a. Strict
compilation and formatting passed, along with 165 focused Linux tests and
one exclusion. Both nodes loaded the four changed modules, reported the
running limit of 20, and served the documented HTTP 409 contract in
their OpenAPI specification. Both were ready and undrained, with matching
backend and frontend manifests. The 451-entry migration inventory was
unchanged, PostgreSQL replication was streaming with zero sampled lag,
and both verified rollback archives were retained.

The OAuth rollout first installed `uf-upstream-20261123-oauth-reader` on
both nodes with digest writes disabled. The reader qualification passed
140 backend tests. The activation qualification passed 194 backend tests
and 59 frontend auth workflow tests. The first activation smoke registered
an app on social-b and exchanged its secret on the reader release still
running on social-a. The stored digest and omission from later app renders
were verified before removing the temporary app. A rollback of digest
writes must retain the reader release or a later digest-compatible build.
The `uf-upstream-20261123-oauth-digest` activation is running on both
nodes. A second smoke registered on social-a and exchanged on social-b.
Both directions passed form and HTTP Basic token exchange, and the
temporary apps were removed. Five running modules matched, both nodes
were ready and undrained, and PostgreSQL reported zero sampled replay lag.
The unchanged 1,983-file frontend artifact matched both nodes. The auth
and app creation sources also matched the deployed source maps.

The `uf-upstream-20261123-smtp-tls` release passed 31 isolated Linux
tests including real loopback TLS negotiations with valid and invalid
relay certificates. The production configuration on both nodes uses
implicit TLS. Each node completed a verified handshake using its running
mailer and configured relay. The probe stopped after SMTP greeting and
QUIT. It did not authenticate or send mail.

The `uf-upstream-20261123-token-scopes` release passed 81 backend tests
covering the scope plug, bearer-token session routes, and legacy password
authentication when explicitly enabled. Both nodes loaded the same
controller and returned HTTP 401 for an unauthenticated session list.
Both nodes were ready and undrained, the 1,983-file frontend artifact
matched, and all 451 migrations were accounted for. PostgreSQL caught up
after the rollout. SMTP verification also passed on both nodes after the
scope rollout.

The `uf-upstream-20261123-home-window` release passed 197 backend tests
with one excluded and eight frontend paging tests. It is running on
both nodes. Two live 20-item pages on each node matched the complete
query in activity order and preloaded object IDs. Application-level
samples were faster in three of four comparisons. One social-a sample
was slower. Both nodes were ready, the 1,983-file frontend build matched,
the migration inventory remained 451, and replication showed zero
sampled replay lag.

The `uf-upstream-20261123-hashtag-readiness-r2` release passed 87 backend
tests and eight frontend tests. Both nodes resolved `:auto` to enabled
from the shared completed migration and returned the same six activity IDs
in order in a live in-service page comparison. Four loaded backend
modules matched on both nodes, along with 1,967 backend paths and 1,983
frontend files. Both nodes were ready and undrained, all 451 migrations
matched, and replication showed zero sampled replay lag. Rollback hashes
were verified before removing both remote staging directories.

The `uf-upstream-20261123-oembed` release passed 197 backend tests and
three frontend card tests. On both nodes the running parser fetched a
live YouTube JSON response, kept the original card URL, and returned the
provider title, thumbnail, and sanitized player. The three changed
modules matched on both nodes. The public checks, 1,967 backend paths,
1,983 frontend files, and all 451 migrations verified. Both nodes were
ready and undrained with zero sampled replay lag. Rollback hashes were
verified and both remote staging copies removed.

The `uf-upstream-20261123-session-activity` release passed 94 backend
tests and 13 frontend tests. The isolated database applied, reverted, and
reapplied the additive migration. In production social-b applied migration
`20261123180000` once against the writer, then both nodes verified the 452
versions and the nullable column. The running session route returned UTC
activity for a used token and no timestamp for an unused token. A repeat
request kept the original timestamp. Both live probes rolled back their
fixtures. The 1,968 backend paths, 1,983 frontend files, public checks,
and rollback hashes matched on both nodes. Both nodes were ready with
zero sampled replay lag.

The responsive preview release passed 115 backend tests and 32 frontend
tests, plus frontend TypeScript, lint, and production builds. An initial
social-b rollout rolled back during an endpoint startup gap. The retry
required two successful HTTP checks before undraining. A live probe then
identified the private listener issue and the corrected release went out
to both nodes. Each node rendered 480×320 and 960×640 JPEGs from the same
attachment with matching hashes. An unsupported size redirected to the
ordinary preview and the repeated size returned the same bytes. Both
nodes verified the same 1,968 backend paths, 1,983 frontend files and 452
migrations, and replication showed zero sampled replay lag.

The opt-in AVIF release passed 116 media and attachment tests, 31 existing
transform and sandbox tests, and 32 frontend tests. The production encoder
on each node returned the same 34,018-byte AVIF for an internal 480-pixel
probe. An initial encode probe on social-a returned an error and passed on
retry. The public preview route served JPEG on both nodes with AVIF off.
Both nodes matched 1,968 backend paths, 1,983 frontend files and all 452
migrations. Both were ready with zero sampled replication lag.

The content-search release passed 40 backend tests and 19 frontend tests.
PostgreSQL built the dedicated GIN index concurrently at 847 MiB and
retained the RUM and summary indexes. The first query plan still
scanned activities. The bounded planner preference used indexed activity
lookups and completed the exact sample in 473 ms on the replica.
In production, social-b registered migration `20261123190000` against the
prebuilt index. Both nodes returned the same 20 status IDs in the same
order for `content:unfathomably`, in 193 ms on social-a and 247 ms on
social-b in the paired sample. The first social-b request took 2.8 s.
Both nodes verified 1,969 backend paths, 1,983 frontend files, 453
migrations, and the running search module. Public checks and rollback
hashes passed, both nodes were ready and undrained, and replay lag was
zero in the final sample. Both release staging copies were removed.

The direct Gancio discovery release passed 67 backend tests and eight
frontend event workflow tests. Both live nodes read the configured Gancio
provider and returned three upcoming items in the 24-result sample.
The cancellation regression used an isolated provider fixture. Both
nodes verified the same three running modules, 1,969 backend paths,
1,983 frontend files and all 453 migrations. Public checks and rollback
hashes passed. Both nodes were ready with zero sampled replay lag.
Release staging copies were removed.

The plain account search release passed 73 backend tests and 19
frontend search workflow tests. Both live nodes ranked the stored
account first from its browser profile link, found it with both
prefixes, and excluded it when one required prefix was missing.
The plain positive query took 538 ms and 815 ms on the two app
nodes. The profile-link probes took about 2.8 s each.
The nodes verified the same loaded account-search module, exact
1,969 backend paths, 1,983 frontend files and 453 migrations.
Public checks and rollback hashes passed, both nodes returned to
readiness, and staging copies were removed.

The Babel 7 refresh passed immutable installs in the isolated build
and canonical frontend tree, the application TypeScript check, scoped
ESLint, and 40 frontend tests. Vite built the frontend and service
worker. All 1,189 runtime file hashes matched both live nodes. The 664
differences in the full build were source maps and the build report.
Both nodes continued serving the verified runtime output without a
static rollout. The existing Yarn peer warning for ESLint remains.

The CSS tooling refresh advanced four pinned or resolved packages. The
immutable install passed in both the isolated and canonical frontend
trees. Stylelint covered eight stylesheets. The related frontend tests
passed 45 checks, including five CSS source provenance checks.
The final Vite build and service worker ran with generated files outside
the stylesheet scanner. All 1,189 runtime file hashes matched both
live nodes. Both nodes kept their running processes. The earlier scratch
build included generated class names and was discarded.

The idempotency release passed 228 backend tests and 86 frontend tests.
Both live nodes verified the loaded plug with a synthetic response
marked `no-store`, followed by a fresh request. Both verified the same
1,969 backend paths, 1,983 frontend files and 453 migrations. Public
checks and rollback hashes passed. Both nodes were ready and undrained,
and replay lag was zero in the final sample. Staging copies were removed.
No frontend source changes were necessary.

The peer idempotency release passed 230 backend tests and 101 frontend
tests. A synthetic successful status response created by the running
plug on each node replayed from the other node, with the original
request ID and body, after removing the source node's test cache entry.
A synthetic `no-store` response stayed absent on the peer. The tests
created no posts. Both nodes verified 1,969 backend paths, 1,983
frontend files and 453 migrations. Both were ready and undrained with
zero sampled replay lag. Public checks and rollback hashes passed.
Both staging copies were removed.

## Compared against current source

- [Pleroma's shared-inbox change](https://git.pleroma.social/pleroma/pleroma/pulls/8029)
  prefers the shared inbox for ordinary unicast, while retaining
  personal inboxes for `bto` and `bcc`. Native ordinary unicast uses the
  personal inbox and retains an existing same-origin fallback. The
  amended native BCC test gives the recipient both inbox types and
  checks that initial delivery chooses the personal inbox. The
  Publisher suite passed 59 tests. Follow-up found that `bto` was validated
  but skipped by recipient indexing and outbound actor selection. The local
  adaptation feeds it through the existing blind-delivery path and keeps
  both blind fields out of the serialized copy. Newly queued blind deliveries
  preserve the personal route after HTTP 404 or 405 using a queue parameter
  also recognized by the pre-upgrade worker. Jobs already queued keep their
  original parameters. The expanded backend qualification passed 215 tests
  with one exclusion.

- [Gancio's delayed event-card hydration](https://framagit.org/les/gancio/-/commit/46b8a0c69fa6cc372c5a9f76e938ff0b64a74211)
  keeps server-rendered Nuxt cards and starts their client behavior on
  viewport approach. The native SPA mounts through React `createRoot`.
  Its federated event panel requests 12 items per page and lazy-loads card
  images. The Nuxt hydration change has no corresponding native phase.
- [Gancio's locale service](https://framagit.org/les/gancio/-/commit/a2c4220cf4eef82268ccafac54e6ec2b3c97bc5c)
  adds a server translator and merges runtime JSON dictionaries using file
  timestamps. Native React Intl loads built locale chunks with custom
  overrides. There is no equivalent runtime locale-file cache in that path.
- [Gancio's event metadata OpenAPI fix](https://framagit.org/les/gancio/-/commit/dd7e0d796600c7afe5bf3238296517b22d9646a5)
  changes a YAML description in the upstream private-metadata route. The
  native Event schema is defined in Elixir structs, and the router has no
  matching generic private event metadata endpoint.

- Gancio's [yearly recurrence label](https://framagit.org/les/gancio/-/commit/c1a6c847d9ac7f77caa25b5cf256bcf398fab9a1)
  and [recurrence type validation](https://framagit.org/les/gancio/-/commit/19d6c5941310a56abed6ec47ddfd0dd7cabb7103)
  apply to recurrence options that the native composer does not expose.
- Gancio's [required date](https://framagit.org/les/gancio/-/commit/08be7261193eb819ea7fb4ab5c798a681229d97a),
  [locale updates](https://framagit.org/les/gancio/-/commit/f5a14b998cd0be1e1a3749194c4757f3e963c54a),
  and [date-model synchronization](https://framagit.org/les/gancio/-/commit/b33a5df6a3622c75cc8896a4fad08e441aad8e8e)
  repair its Vue calendar widget. The native composer uses required browser
  datetime inputs controlled by its draft reducer. Its submit action checks
  the schedule again, and the browser owns display localization of the
  input. Draft tests cover fresh and existing event schedules.

- [Mastodon's ML-DSA-44 test update](https://github.com/mastodon/mastodon/pull/41453)
  enables its feature-specific tests on an OpenSSL 3.5-capable runner.
  The isolated native runner explicitly asserted that OTP advertised
  ML-DSA-44 and passed 32 HTTP signature and data integrity tests.
  Both live nodes run OTP 29 linked to OpenSSL 3.0.13 and report the
  algorithm unavailable. This qualifies the existing native path on a
  capable runtime. Live support still requires a runtime upgrade.
- [Mastodon's Crowdin update](https://github.com/mastodon/mastodon/commit/d811122ce923cafd5eb9578717ecb55599df71a5)
  changes 162 distinct message IDs. Three match the native catalog in
  four locale entries. The Estonian and Japanese account actions use
  Mastodon's feed terminology, while the native action uses lists.
  The other two are Estonian empty states. Native already has equivalent
  translations using its user-block and hidden-domain terminology.

- [Pleroma #8014](https://git.pleroma.social/pleroma/pleroma/pulls/8014)
  removes two unrouted PleromaAPI controllers. Neither controller exists
  in the canonical backend. Browser session list and revoke actions use
  the separately routed TwitterAPI controller under the authenticated
  session routes.

- [Discourse #46611](https://github.com/discourse/discourse/commit/ed56f557133b6c0ffd2afb003d2d9a848c00c168)
  filters watched-chat notifications by scope in its MCP tool. Native chat
  and notifications use the application API. The Discourse MCP tool and
  watched-thread notification type have no native counterpart.

- [Pixelfed's signed GET test fix](https://github.com/pixelfed/pixelfed/commit/bd1dad461887adb2f98fe2963708868179ef9c05)
  replaces a hard-coded test host with the configured application host.
  The native BlockSync GET fixture already derives both target and authority
  from `Endpoint.url()`, including an explicit port. The follower sync
  signature fixture also builds its inbox target from the configured endpoint.

- [Mastodon #41845](https://github.com/mastodon/mastodon/commit/38fed42d584cdfa059d02f1ec7bbf81a6f01c739)
  removes the inner textarea wrapper's scroll container in fullscreen.
  The native composer uses a Lexical contenteditable which grows with
  its content. The outer modal overlay owns the vertical scroll. The
  upstream wrapper and its fullscreen overflow rules have no local owner.
- [Mbin #2270](https://github.com/MbinOrg/mbin/commit/3810551d5bd79fac32cfd3bfb1e989598224eec5)
  converts Doctrine sort literals to its newer enum, supplies Symfony
  injection targets and validates the staff table's sort direction.
  The native admin user list passes a fixed set of filters and page
  parameters to its Ecto search. The matching sort-direction input and
  Symfony or Doctrine dependencies are absent.
- Mbin's [Bulgarian](https://github.com/MbinOrg/mbin/commit/916bba8b493414530616d3bede74ad798dd2031b),
  [Portuguese and Swedish](https://github.com/MbinOrg/mbin/commit/3bce48137546df98696ac6d2b4ccaef9c45bfc48),
  and [German](https://github.com/MbinOrg/mbin/commit/f50fe4936dcde6dc9b253a01b2eed601bfd6b2fc)
  patches change 128, 27 and 14 distinct top-level Mbin message keys,
  respectively. None matches a message ID in the native FormatJS source
  catalog. The [contribution policy](https://github.com/MbinOrg/mbin/commit/38018806149c3464c9ec08ce2f1ac1fded0a3ed2)
  applies to upstream contributors. The [1.11.1 version bump](https://github.com/MbinOrg/mbin/commit/6d04519c09ce4b42acf791359e770c7fff5d4840)
  changes Mbin version metadata in two files.
- [Gancio's event-message authorization](https://framagit.org/les/gancio/-/commit/091b06ba4cf660e31900ba10536dfca6fd3dcdc5)
  restricts its standalone event message list by author and staff role.
  Native event participation messages are returned through the
  participation-request endpoint. It checks the event actor against the
  authenticated caller before querying pending Join activities. The
  existing controller tests exercise owner access and non-owner denial.
- Gancio's unconfirmed-event changes for its [event list](https://framagit.org/les/gancio/-/commit/0c25a769151e6248e6f655da16ed1176c0318039),
  [staff queue](https://framagit.org/les/gancio/-/commit/0b532a84b332c9c6725e050e2511444a24f34c1e)
  and [federation route](https://framagit.org/les/gancio/-/commit/eb600c01ff557828272ef65f8e0c60d8d7415162)
  depend on its event approval workflow. Native event creation publishes
  through ActivityPub under the selected audience. The native approval
  workflow applies to attendance requests. Calendar reads check event
  visibility against the stored Create activity before encoding.
- Gancio's [calendar title and source](https://framagit.org/les/gancio/-/commit/99f1580c798c7e0e9fd764d02a25552fd115fd81)
  and [feed query follow-up](https://framagit.org/les/gancio/-/commit/66d90eca4766605b6ad3b3343bacd2705083dacc)
  describe a refreshable multi-event calendar feed. The native routes
  serve individual event downloads, which already include the event URL
  and a plain-text DESCRIPTION covering [Gancio's description change](https://framagit.org/les/gancio/-/commit/ad712e3032af2cd8f7325efc04ba546377d3d6bd).
- [Discourse #46217](https://github.com/discourse/discourse/pull/46217)
  scopes notification cleanup after a refused topic request. Native
  status reads check visibility and return not found on refusal. There is
  no notification cleanup in that read path.
- [Discourse #46098](https://github.com/discourse/discourse/pull/46098)
  rechecks channel membership access before a chat mention is created.
  The native ChatMessage validator requires exactly one recipient and
  checks that the recipient can accept the sender's message. Chat history
  reads are scoped to the requesting user's chat. There is no mutable
  channel membership in this path. Rechecking notification preferences
  when native push jobs run is a separate comparison.
- [Discourse #46333](https://github.com/discourse/discourse/pull/46333)
  applies communication preferences to its group private-message watcher
  job. The native activity notification recipient pipeline already
  separates recipients whose relationship or thread preferences suppress
  delivery. It has no group-private-message watcher job.
- [Discourse #46160](https://github.com/discourse/discourse/pull/46160)
  limits the Assign plugin's group notifications to readers with target
  access. That plugin's topic and post assignment workflow has no native
  counterpart.
- The 19 empty Pixelfed merge deltas were checked by resolving each commit
  and its first parent's Git tree. All 19 pairs have identical tree IDs.
  The full SHAs and tree IDs are recorded in
  `upstream-useful-followup-20261123/empty-merge-dispositions.tsv`.
  The merged commits keep their own review entries.
- The 41 release-note-only commits were checked against their first parents.
  Each patch changes one changelog and contributes no direct source change.
  `upstream-useful-followup-20261123/release-note-dispositions.tsv` records
  the full commit and patch hashes. Any referenced implementation retains
  its own applicability review.
- The 59 Composer-only and 12 Bundler-only commits affect PHP or Ruby
  resolutions absent from native builds. Exact patch hashes are recorded
  in `upstream-useful-followup-20261123/foreign-lock-dispositions.tsv`.
  The 27 Bonfire Mix lock commits changed no package name present in the
  canonical backend lock. Changed dependency names and patch hashes are
  recorded in `upstream-useful-followup-20261123/bonfire-mix-lock-review.tsv`.
  This covers the lock changes themselves. Separately pinned Bonfire
  component source may still inform native behavior.
- Discourse's [mixed dependency update](https://github.com/discourse/discourse/commit/ed1a26fe07bbda10def833a470cb029796c35d7d)
  updates `follow-redirects` in JavaScript alongside its Ruby lock. The
  native frontend lock contains neither `follow-redirects` nor the
  `http-proxy` integration receiving the changed resolution.
- Discourse's [checkout retry](https://github.com/discourse/discourse/commit/b1e68b1fbb6ddf611e7fd84e406d9f0ea4fb1293)
  wraps a particular GitHub Actions checkout with Git HTTP low-speed
  thresholds. Both native pipelines use GitLab Runner checkout, with
  no equivalent workflow step to update. Its [workflow concurrency change](https://github.com/discourse/discourse/commit/1a166f40bbb855f6fad784557a82dad339e00af1)
  is also keyed to GitHub event and ref semantics. The frontend GitLab
  pipeline already marks its jobs interruptible. The backend stage order
  keeps release work behind its applicable test jobs.
- BookWyrm's [Stylelint pin](https://github.com/bookwyrm-social/bookwyrm/commit/0cc58019bd2624a5e426801af94fc40830c4291c)
  and [peer install flag](https://github.com/bookwyrm-social/bookwyrm/commit/3711c97b424389252950eba5d8d045b8b5deee09)
  address its ad hoc npm CI install. Native frontend lint runs the
  lock-pinned Stylelint 17.16.0 and SCSS config through Yarn.
- Fedify's [adapter release gates](https://github.com/fedify-dev/fedify/commit/96a7b929d4cae3118f9515f65cf807633664e170)
  add its MariaDB and Redis adapter suites to the publication job graph.
  Native backend releases follow the test stage in GitLab and have no
  matching Fedify adapter jobs. The manual HA release uses separately
  recorded qualification and per-node runtime checks.
- Bonfire's [test partition change](https://github.com/bonfire-networks/bonfire-app/commit/e5f0bec97633b30c38149b63902986273417d0b2)
  adjusts two suites in its GitHub matrix. Its [cancellation guard](https://github.com/bonfire-networks/bonfire-app/commit/1cb75797dc0db808080d8c11ab4893f826213309)
  protects running tests from an empty successor workflow, and its
  [release status change](https://github.com/bonfire-networks/bonfire-app/commit/76169350450b5aa7caf48bac368326343614df14)
  marks an empty release workflow cancelled. Native GitLab runs use
  different test stages and have no matching cancellation actions.
  The other three Bonfire workflow-only commits modify its
  localization extraction or GitHub Action versions.
- Discourse ActivityPub's [ActiveSupport](https://github.com/discourse/discourse-activity-pub/commit/6c68de5)
  and [Rack](https://github.com/discourse/discourse-activity-pub/commit/fff97b5)
  updates modify its Ruby dependency lock. The native receiver and its HTTP
  stack run on Elixir, Plug, and Cowboy without those dependencies.
- Mbin's [scoped cache clearing](https://github.com/MbinOrg/mbin/commit/83516a2b0d4fcae6566af0e510f800405a1416b5)
  and [Valkey snapshot volume](https://github.com/MbinOrg/mbin/commit/246227d89b522d40eea39fdb4821f9acb0f65fa1)
  preserve sessions stored in its Redis-compatible service. The native
  Phoenix endpoint uses a signed cookie session and the HA release has no
  Redis cache flush step.
- Mbin's [controller and model cleanup](https://github.com/MbinOrg/mbin/commit/3e42e94b2dc304c1d2695f243ba074287affee63)
  mostly updates Doctrine collections, DTOs, CommonMark parser interfaces,
  and entity vote ownership. Native bookmarks and account feeds already
  enumerate query results, and push subscriptions already return HTTP 404
  when absent. Native chat validates its resolved account participants,
  report delivery has no corresponding public serializer, and application
  JSON does not embed an OAuth owner DTO. Login compares email against
  PostgreSQL `citext`, and app-provided avatar URLs already have an explicit
  fallback for missing media. The native notification read operation is
  explicit and does not implicitly mark a notification when viewing a post.
- The nested comment and group parts of Mbin's instance block change apply
  its query filters to children and allow exceptions when opening an
  explicitly selected magazine. Native group feeds and context pages
  already apply the account block query before pagination. It checks the
  activity author, object author, and domains of stored recipients.
  Nostr thread parent expansion uses the same filtered group query.
  Explicit group navigation continues to honor the viewer's domain blocks.
- Mastodon's [account and notification CSS removal](https://github.com/mastodon/mastodon/commit/8283adad02327ef32bd29ffd3862a462caafc61f)
  and [composer and navigation cleanup](https://github.com/mastodon/mastodon/commit/d601964ac2eb4c0b423dba96283c25ac26dd8b76)
  remove selectors and CSS modules absent from native styles. The native
  account header uses `handleCopy` as a React event handler.
- Mastodon's [PostCSS preset update](https://github.com/mastodon/mastodon/commit/a6ada47f4889a0c39dbe87914c26d875d858ba2e)
  updates an absent package. Native PostCSS uses Tailwind, Autoprefixer
  and cssnano. Mastodon's [FFmpeg Docker update](https://github.com/mastodon/mastodon/commit/142b71643a1cab6d55e2c166e2ac6186922d4689)
  upgrades its source build. Native Docker installs the distribution
  ffmpeg package and the production encoder has a separate contract.
- Mastodon's [FormatJS unplugin rollback](https://github.com/mastodon/mastodon/commit/2cb09126f29cfc97f9b50c415f3aab753bc5c49f)
  changes a package absent from the native frontend. Native locale extraction
  and compilation use the FormatJS CLI.
- Mastodon's [Terser update](https://github.com/mastodon/mastodon/commit/ffbb3e4e964feb1f05f26638c79639197fac0710)
  picks up a [source map fix](https://raw.githubusercontent.com/terser/terser/v5.51.3/CHANGELOG.md).
  Native Vite builds use the default minifier and compile the service worker
  through `injectManifest`. The Terser lock entry is transitive through the
  Workbox Rollup plugin and has no corresponding use in that release build.
- Mastodon's [Type-Fest major update](https://github.com/mastodon/mastodon/commit/b2228ee77a76a26c29f694e4bfbb22e7b3a61d26)
  reaches version 6.0.3, whose release fixes concern `Exact`. Native code
  imports only `PartialDeep` for frontend test fixtures. This comparison
  found no local behavior requiring the major update.
- Mastodon's [bulk import fixture](https://github.com/mastodon/mastodon/commit/b9c5136034eaf9a3e8999eca6089864568093aea)
  uses the Rails model's symbolic state defaults. Its
  [HTML classes test repair](https://github.com/mastodon/mastodon/commit/7913777c6f4b6745cf2316e773814b04a556f6bb)
  supplies the test's own account instead of selecting the last account
  from the database. Both changes are confined to Ruby test fixtures.
- [Discourse #46691](https://github.com/discourse/discourse/pull/46691)
  applies notification-type restrictions to a list branch that skipped them.
  The native ordinary list, grouped list, and grouped count each use the shared
  notification query, which applies included and excluded types up front.
- [Discourse #45746](https://github.com/discourse/discourse/commit/2ef58dc9465c99bd0d63842aa00a791afce1c60b)
  aligns normal and urgent header chat badges. The native sidebar and thumb
  navigation each use their shared icon counter for both chat and general
  notifications. The separate chat pane reads the same unread-chat count.
- [Discourse #46635](https://github.com/discourse/discourse/commit/c104b5df07cafb08bf19af573d5551db0f91246d)
  changes links in staff review and AI triage notices to the author.
  Native report notifications are dispatched to authorized report reviewers
  and the report webhook, with no corresponding author notice template.
- [Discourse #46425](https://github.com/discourse/discourse/commit/ea0efdc105e0598f65727f0a34815274e5bff474)
  consolidates two notices for a moderator silence. Native account
  deactivation writes a moderation log entry. It has no corresponding
  timed silence or duplicate user notice.
- [Discourse #45685](https://github.com/discourse/discourse/pull/45685)
  applies revision visibility to a private-message title in mail. The
  native conversation view renders the participant's last status through
  the ordinary viewer-aware StatusView. Chat notifications refer to message
  content. Neither path projects a historical PM title.
- [Discourse #46152](https://github.com/discourse/discourse/pull/46152)
  protects group counts in mail and chat mention hints. Native chat
  targets accounts and does no group mention expansion. Group cards
  apply follower privacy before looking up counts and have an existing
  regression for anonymous, authenticated, and owner views.
- [Discourse #45588](https://github.com/discourse/discourse/pull/45588)
  checks group visibility at a notification preference endpoint. Native
  notification settings apply to the authenticated account. The group
  member directory separately checks the caller's role in that group.
  Existing HTTP tests cover ordinary readers, group owners and group
  moderators.
- [Discourse #46627](https://github.com/discourse/discourse/pull/46627)
  marks an individual menu item read when its link opens in another tab.
  Native notifications acknowledge the timeline on load or explicit action.
  Individual notification links have no comparable read-on-click contract.
- [Mastodon's missing contact fix](https://github.com/mastodon/mastodon/commit/a0a06e1e1ca19dbf9e91fe4e7e4f4b939fc411f7)
  guards an account widget and email link in its About page. The native About
  page renders configured HTML or an instance title and description. It has
  no admin contact widget. The [composer scroll fix](https://github.com/mastodon/mastodon/commit/38fed42d584cdfa059d02f1ec7bbf81a6f01c739)
  targets the internal textarea scroll wrapper. The native Lexical editor has
  no such wrapper, so its layout requires no equivalent patch.
- [Gancio's announcement detail access change](https://framagit.org/les/gancio/-/commit/e24d2a3b2f2429fe3bfd3404408fed78c68c22a3)
  applies to Gancio's public detail endpoint. The local detail route is
  privileged and the public list applies the stored publication window.
- [Gancio's request-time defaults](https://framagit.org/les/gancio/-/commit/11262eeadcd64d64f36a32a18d67acf73f7595d2)
  fix a module-load date and a setting captured before initialization. The
  native event lifecycle computes UTC time during projection, and the
  direct Gancio adapter computes its start filter on a cache miss.
  The adapter explicitly excludes recurring occurrences. Gancio applies
  that option to the public event list and the configured home collection.
  The latter uses `limit` where the former uses `max`. The adapter now
  requests the same bound under both names.
- Gancio's [collection tag fix](https://framagit.org/les/gancio/-/commit/98c65dfb454ad2f27a9a03f6cc8f491a66edaa74)
  quotes its PostgreSQL join-table identifiers. Native discovery queries
  the indexed Event JSON tag through Ecto. Direct Gancio discovery filters
  the tags returned in the event response.
- Gancio's [frequency validation](https://framagit.org/les/gancio/-/commit/7537d80c9c8d7b199379b03d3b5e124386612908),
  [frequency controls](https://framagit.org/les/gancio/-/commit/9d3916abca72716be7af8bdc2927a686e70b4034),
  and [form cleanup](https://framagit.org/les/gancio/-/commit/8425dfe55eef7c56c3b22a70c6d2ca0282bb9b67)
  apply to its recurrence editor. The native composer creates a single Event
  with its own schedule and exposes no recurrence fields.
- [Gancio's PostgreSQL tag search](https://framagit.org/les/gancio/-/commit/1583695794e9315d9a02e6162c97dab2c4634644)
  corrects quoted identifiers in its tag join. Native discovery indexes the
  Event JSON tags in its existing search document. A regression verifies that
  tag-only search matches a public event and excludes a private event with the
  same tag.
- [Mbin's iframe containment](https://github.com/MbinOrg/mbin/commit/34af64705cb35d60cca8be16044cd55b8a47f712)
  isolates remote embed markup. Native oEmbed preview already renders in
  `SafeEmbed` with an opaque sandboxed document. Other Markdown surfaces
  need a separate comparison with Mbin's later renderer fix.
- [Mbin's Note/Page type check](https://github.com/MbinOrg/mbin/commit/99933a99c5760a69f26fb24b25222ba716a0bb86)
  protects an ORM lookup that must return a particular entity class. Native
  duplicate Create returns a generic Activity only after its actor matches.
  The stored Object remains unchanged unless an explicit compatibility
  upgrade passes its identity, authority, audience, and context checks inside
  the object lock. Standard and custom Update paths keep the stored type.
  The peer's entity-class guard therefore has no equivalent local call site.
- [Mastodon's posting defaults change](https://github.com/mastodon/mastodon/commit/47c3a7dafa52551850756744e189beb447fc2c48)
  removes a disabled-design branch and legacy Rails fields. The native
  frontend already uses one React preferences control for the composer and
  owns profile discoverability separately.
- [Fedify's retry reporting patch](https://github.com/fedify-dev/fedify/commit/2bd3774f3c1a009a5841157b30f9b33ffbf9e768)
  reports abandonment when a previously dispatched delivery needs an absent
  optional retry queue. Native delivery retries and snoozes the existing Oban
  job. Initial enqueue already returns an explicit error, and there is no
  second queue handoff at the point patched by Fedify.
- [BookWyrm's shelf filter order](https://github.com/bookwyrm-social/bookwyrm/commit/52eede1a439063c57bb4e772598cb7999d17eb46)
  fixes a Django query type change after text search. The local shelf listing
  builds an Ecto query scoped to the reader and shelf and then sorts it. It has
  no matching text-search stage.
- [BookWyrm's ISBN display condition](https://github.com/bookwyrm-social/bookwyrm/commit/91c1fe2a2aa5cfaeae6ec5612825b21f120fc0ff)
  restores ISBN-10-only records to its identifier block. The native reading
  card and Worlds search already fall back to ISBN-10, and the book query
  validates the two identifier slots independently.
- [NodeBB's grouped chat edit indicator](https://github.com/NodeBB/NodeBB/commit/b04f482eb068e9421bed35c335232164a27fc5b5)
  fixes where the existing message-edit marker is rendered. Native chat has
  list, create, delete, and read endpoints. There is no native edit operation
  or edited-message field for the corrected display to consume.
- [Bonfire's received-history default](https://github.com/bonfire-networks/bonfire-app/commit/abb582d82d045308e9a21f7e5a4d5c424d555cad)
  drops peer edit history because Bonfire has no reader for it. Native status
  history and moderation consume those records, and existing MRF policies
  process them. Disabling the feature would discard information exposed by
  the native history endpoint.
- Pixelfed's [reply visibility patch](https://github.com/pixelfed/pixelfed/commit/1483d0391973582b61587466a43856469ef85285)
  checks the reply author's audience. Native context and paginated descendants
  query each reply's recipients and verify both stored audiences when rendering.
  The regression test exercises following the parent and the replier separately
  in both endpoints.
- Pixelfed's [reply pagination change](https://github.com/pixelfed/pixelfed/commit/02e8298ff3eb6fc08c043e9dc2f08fdfcb9053aa)
  moves recipient and account filters ahead of pagination. The native context
  collection already applies recipient, block, blocker, and filtered-account
  restrictions in its query before keyset pagination. It retains the native
  rendering checks for the activity and object audiences.
  The [merge](https://github.com/pixelfed/pixelfed/commit/07ea022b9f67d4328c1bcfdc46a34fc6b01d842a)
  has the same tree as the patch branch, with no additional merge edits.
- Pixelfed's [Undo Follow builder](https://github.com/pixelfed/pixelfed/commit/83cc446ff26cc6837c092cd8997e7a82d5424220)
  shares identity fields between Follow and Undo. The native unfollow
  transaction fetches the stored Follow and embeds that exact activity data
  in the Undo, retaining the original Follow ID.
- Pixelfed's [actor JSON encoding fix](https://github.com/pixelfed/pixelfed/commit/a2ad81fe20f0d5f7b036c81ba63c35d74d8a7bdf)
  disables optional slash and Unicode escaping in PHP. Native actor
  documents use Phoenix's Jason renderer with its default JSON escaping,
  which already preserves slash and Unicode literals in these responses.
- Pixelfed's [Delete recipient change](https://github.com/pixelfed/pixelfed/commit/6363bedf34937a1a0e223ba8a2ba137640e31e24)
  reuses the post's audience for delivery. Native Delete already preserves
  the stored object's audience, and the publisher also consults delivery
  receipts and known remote interactions. A regression through CommonAPI
  and the publisher confirms the parent author's inbox and an explicitly
  addressed peer's inbox both receive jobs without prior delivery receipts.
- BookWyrm's [undated author books ordering](https://github.com/bookwyrm-social/bookwyrm/commit/bb6c16f0ef5b847d2ab814e2daec920261700a25)
  applies to its chronological author bibliography. Native catalogue search
  lists authors, works, and editions by local record ID. Publication dates
  are displayed as metadata, and there is no date-ordered author bibliography
  query to adjust.
- BookWyrm's [ordered collection deletion fix](https://github.com/bookwyrm-social/bookwyrm/commit/6f10528a34f32dadb985f86eca034c4c511e76bd)
  handles collection models without a user field. Native bookshelf entry
  removal accepts a reader and locks that reader's entry inside the database
  transaction. The removal does not broadcast a collection Delete.
- Gancio's [event status change](https://framagit.org/les/gancio/-/commit/df6d5bf733981452739011c6faab526bc16290d0)
  also inserts lifecycle text into its ActivityPub summary. Native status
  creation stores the author's spoiler text in `summary` and compatible
  clients display that field as a content warning. Keep the lifecycle in
  `eventStatus` and use the qualified readable fallback in native text
  projections. Adding the fallback to the federated summary would alter
  content-warning behavior.
- Gancio's [disabled federation inbox gate](https://framagit.org/les/gancio/-/commit/7d01aad5d5cb1f2ac12c9c15f43a28b4f1543d05)
  is already covered by the native ActivityPub controller's shared
  `FederatingPlug`. Every inbox action halts before processing the
  activity when federation is disabled.
- Gancio's [calendar image import](https://framagit.org/les/gancio/-/commit/54581252f66a3bf77386ca0674b38fc06972693d)
  parses image links while importing a calendar. The native event editor
  and its API use uploads and stored ActivityPub events. The calendar
  route exports only, so there is no matching import path to update.
  The same boundary applies to Gancio's [bounded calendar URL importer](https://framagit.org/les/gancio/-/commit/4a3e592ee8e89de0b910f342dd574597324cf345).
  Native image links in exported calendars are generated from stored
  attachments. Encoding an export does not make an HTTP request.
- Pixelfed's [collection policy commit](https://github.com/pixelfed/pixelfed/commit/6f473fdd5d3721d0a0aa81390f3a20a6fde4eebb)
  adds profile collection permissions and remote-policy refresh behavior.
  Native profiles expose `interactionPolicy.canFeature`, but native bookmarks
  are private and there is no public profile collection feature for this
  policy to govern. The feature does not map to current native behavior.
- Pixelfed's [inbox signature gate](https://github.com/pixelfed/pixelfed/commit/f80a46703761be9ec50d5c9332ae21a366462ef7)
  rejects requests before queueing unless the legacy Signature header has the
  required fields. Native inbox processing already rejects malformed
  signature errors in `HTTPSignaturePlug`. It also supports RFC 9421 Message
  Signatures and sends invalid signatures from known actors through the
  durable retry path so a rotated key can be refreshed. Copying the legacy-only
  gate would break those native paths without evidence of an equivalent queue
  problem.
- Pixelfed's [Story deletion authorization fix](https://github.com/pixelfed/pixelfed/commit/f8ce35bb05abeccc86a66d4f8fc6363733326f62)
  restricts deletes to the owning remote profile. Native ActivityPub has no
  Story object or expiration worker, so there is no matching deletion path.
- Pixelfed's [Delete signer binding change](https://github.com/pixelfed/pixelfed/commit/a782bba6363838a04883de8685499576ad8ba3ce)
  requires the key owner's actor URL to match the claimed actor. The helper
  was introduced by [the preceding actor URL commit](https://github.com/pixelfed/pixelfed/commit/d9d2a9d2e6891f6c1269da9c9c4051676e4c7098).
  The native inbox pipeline maps a verified signer to the activity actor using
  canonical URI identity; signature-recovery jobs retain the same actor check
  or require the separate authenticated forwarded-activity verifier.
  `DeleteValidator` independently checks the target author's authority, with
  same-host spoof regressions. These commits have no uncovered native gap.

## Comparisons in progress

- The branch inventory in
  `upstream-useful-followup-20261123/js-lock-branch-dispositions.tsv`
  compares the highest stable version per major, per upstream patch.
  For Gancio it found 70 rows where the native branch is already at or
  above the upstream target, 107 newer same-major targets, 29 targets on
  unshared majors, and one upstream removal. For the two Mbin patches
  the corresponding counts were 69, 6, 41, and 98. Removals in the
  upstream lock do not establish that the native consumer can remove
  the package. Same-major targets still need consumer and release review.

- The mixed Mbin OAuth and Markdown patches change npm resolutions for
  147 and 126 dependency names. The native Yarn lock contains 102 and 111
  of those names, respectively. Exact before/after and native versions
  are in `upstream-useful-followup-20261123/mbin-js-lock-overlap.tsv`.
  The Babel 8 branch is separate from the native Babel 7 branch.
  Native Vite, Rolldown and Vitest already exceed the cited Mbin versions.
  The remaining shared changes need release-specific comparison.
- A separate legacy OAuth credential conversion would remove historic
  secret readback for the owner and admin endpoints. Existing rows were
  kept during the rolling update to preserve that contract. Plan the
  conversion with credential recovery and rollback before changing those
  rows. The preflight checked 5,954 existing apps and found no collision
  with the digest marker.
- [Pleroma's search window change](https://git.pleroma.social/pleroma/pleroma/pulls/8040)
  introduces a status index and continuation state. Native status search
  currently joins activity rows to indexed object expression queries,
  supports content or summary filters, and ranks GIN/RUM results.
  Pleroma walks recent object ID windows and returns descending object
  IDs. Native GIN search sorts by the combined content and summary
  text rank, then activity timestamp and ID. Returning an early page
  from a recent window would skip higher-ranked older results. A native
  optimization has to preserve the global ordering across windows.
  Both live nodes use DatabaseSearch with RUM enabled. Pleroma's window
  path applies to GIN, and its index rebuild refuses an existing RUM
  index. The native expression index covers English `content:` queries
  without changing rank. The stored-vector sample matched the equivalent
  expression for 5,809 rows. The migration keeps indexing the live
  expression so historical vector differences cannot remove results.
- [Gancio's pnpm refresh](https://framagit.org/les/gancio/-/commit/1a791e3893c4943501a53387bf7a10aac671d979)
  changed versions for 167 package names also found in the native Yarn lock.
  Before, after, and local versions are recorded in
  `upstream-useful-followup-20261123/gancio-js-lock-overlap.tsv`.
  [Rolldown 1.2.19](https://github.com/rolldown/rolldown/releases/tag/v1.2.19)
  changes compatibility for older Linux x64 CPUs. The qualified release
  was built with the Windows binding, and the Linux runner's CPU
  applicability remains separate.
  The remaining version changes need individual applicability and release
  age checks before any further native lock updates.
- The Babel 7 lock trial selected exactly 13 changed resolutions under
  the existing one-week gate. Workbox, React Hooks linting and the
  compile-time parser consume the changed packages. Babel core resolved
  to 7.29.13 and the parser, generator and runtime to 7.29.14.
  The locked parser now accepts a type export before its corresponding
  import. The previous locked parser rejected the same fixture.
  [Babel 7.29.13](https://github.com/babel/babel/releases/tag/v7.29.13)
  [Babel 7.29.14](https://github.com/babel/babel/releases/tag/v7.29.14)
- Of the six newer same-major Mbin targets, Babel runtime and four CSS
  tooling libraries were qualified and adopted. The selector parser
  fixture verified that the terminator of a hexadecimal escape is
  consumed before the next character. [Selector parser 7.1.7](https://github.com/postcss/postcss-selector-parser/releases/tag/7.1.7)
  [Specificity 2.4.3](https://github.com/bramus/specificity/releases/tag/v2.4.3)
  [CSS Color Parser 4.2.7](https://github.com/csstools/postcss-plugins/commit/c858e3839e2ee2a3b80b8a4d6098a1cc0dae307c)
  [CSSTree syntax patches 1.1.16](https://github.com/csstools/postcss-plugins/commit/c309ca6fa232331beba6967ae7323c28d6d7a076)
  The published tldts-core 7.4.20 change recognizes the unspecified IPv6
  address. The installed test cookie jar loads the CommonJS tldts entry,
  which bundles its own core. The registry has no corresponding tldts
  7.4.20 package. A future parent update should verify that bundled entry.
- Of Mbin's 41 targets on a different major, 11 are below the native
  major. The other 30 are 28 Babel 8 rows and two lint or tokenization
  dependencies. Native ESLint consumers request globals 14 or 15.
  Babel 7 and loose-envify request js-tokens 4. Direct overrides would
  cross those consumers' supported ranges.
- The checked Gancio event list accepts a query and a page number.
  The live provider returned a 31-event browse collection. A title query
  returned 24 events outside that collection, and the description flag
  returned the same 31 IDs without either description field. Keep search
  within the configured provider's browse collection. The existing
  bounded adapter can already match descriptions if a deployment includes
  them in that response.
- Compare the remaining source families. Keep the previous Mastodon and
  Pleroma follow-ups open until the relevant local paths are decided.
- Mastodon's [ESLint JSDoc update](https://github.com/mastodon/mastodon/commit/e7e03531aae3ba7efb20bdee9070b4228491fb7e)
  applies to a native lint consumer. The npm timestamp clears the
  native age gate on November 26 at 07:22 UTC. The [type-fest 6.0.3 update](https://github.com/mastodon/mastodon/commit/b2228ee77a76a26c29f694e4bfbb22e7b3a61d26)
  clears it the same day at 07:47 UTC. Native type-fest 5.10.0 is used by
  the test factory's PartialDeep type, so compare that type across majors.
- Mastodon's [Vitest update](https://github.com/vitest-dev/vitest/releases/tag/v5.1.1)
  has relevant worker cleanup and test reporting fixes. The npm publish
  timestamp is November 18 at 07:35 UTC, so it clears the one-week Yarn
  gate on November 25 at 07:35 UTC. The Rollup 4.68.5 package from Gancio's
  lock clears that gate on November 24 at 08:44 UTC.


## Review batch, 2026-11-24 UTC

This batch adds 19 SHA matched patch reviews: 16 Mastodon, two Gancio, and one Fedify. It found no new product source change to deploy. The Mastodon Vitest patch applies to the FE test toolchain, but the project's one week package age gate defers it until 2026-11-25 07:35 UTC. The gate was not bypassed.

| Project | Commit | Review disposition |
| --- | --- | --- |
| Mastodon | `6c5d3bb4f25b26679cf6d113593e8c2e174a6b39` | CodeQL workflow digest only; neither canonical workflow tree uses this action. |
| Mastodon | `1e0835da14835fc521cc1d3b2a95f418f87f900a` | Renovate grouping for Storybook; the FE has no Storybook dependency. |
| Mastodon | `16c32751f55a7f87eb00eea39ea547df63c1930c` | Storybook ESLint plugin bump; the FE has no Storybook dependency. |
| Mastodon | `bdd9d2615f6a535640d78617bda3ccdfb8b70153` | Storybook bump; no matching FE tooling. |
| Mastodon | `c6a462d21dffddf6d006c43ca3586cbc89568907` | Ruby setup action bump; no Ruby workflow in either canonical tree. |
| Mastodon | `f08a0fc3ab18e1b6cf7b63b7dd43bbd9788f1d0a` | Bootsnap lock update; Ruby dependency is not used by BE or FE. |
| Mastodon | `fe0534c6f41e772295a6c70430a21219a8a787ae` | Stoplight lock update; Ruby dependency has no native consumer. |
| Mastodon | `075f7506afa2380bc91494ee3af42b23d0034bd9` | Storybook bump; no matching FE tooling. |
| Mastodon | `3b6ac4c1935174e3c65bd8e471d9b6b75a40188e` | FormatJS unplugin bump; the FE does not use this package. |
| Mastodon | `7f3c5bd217db57a9622df577dcdd94ccc5fd766b` | RuboCop lock update; native lint uses different toolchains. |
| Mastodon | `d2cab540b0b5388775b6ad080376edd23633602a` | Rack OpenTelemetry instrumentation version only; the BE uses OTP telemetry and has no Rack layer. |
| Mastodon | `ac35750de03115c4e0f205fc20c695b6807a7f36` | WebMock test dependency bump; Ruby test dependency is not used here. |
| Mastodon | `8280ae41f34f8f6da81dbc2f96d328762aeb72b3` | OmniAuth lock update; native OAuth flows do not use the Rails library. |
| Mastodon | `4a809e00e5bba9394210d9e6cb3cf18c764c03fd` | Vitest 5.1.1 includes runner fixes relevant to FE qualification. FE currently locks 5.1.0; Yarn blocks the release until the recorded age gate clears. |
| Mastodon | `13def710c1de423edbc4b7979938ce4d4b7a1a1b` | Rack proxy lock update; Ruby proxy dependency has no native consumer. |
| Mastodon | `f737918b13850b379f96f9639c84bd2733ed3b9b` | Chromatic action digest only; no Chromatic or Storybook workflow exists in the canonical trees. |
| Gancio | `add4534ecada803587ee6d52832e99cc15d21d82` | Upload storage already rejects absolute paths, dot segments, backslashes, NUL bytes, and symlink targets. Media APIs resolve object IDs or signed remote URLs; there is no wildcard local file route to port. |
| Gancio | `7bb62c31ea7a2e05aa1ec108da5e88c676069240` | User registration already goes through `User.register_changeset/3`, whose cast list excludes role and activation fields. Admin account actions use dedicated scoped endpoints; no arbitrary body update is exposed. |
| Fedify | `5b398289e4a5c2b1720522419ee4106c339a66d1` | Re-audit found that signature fallback and the closed-connection retry could reset `RemoteDocument.post/4`'s 30 second budget. A shared publisher budget now spans the complete delivery attempt. |

## Mastodon interval completion, 2026-11-24 UTC

The latest 30-commit Mastodon interval is now patch-reviewed in full. This
batch records explicit dispositions for the 14 remaining commits. It found no
new product-source change to deploy. Two FE tooling updates remain useful
follow-ups subject to the existing npm age gate.

| Project | Commit | Review disposition |
| --- | --- | --- |
| Mastodon | `8283adad02327ef32bd29ffd3862a462caafc61f` | Removed 365 Mastodon-only SCSS rules; the native FE does not use those selectors or stylesheet modules. |
| Mastodon | `b9c5136034eaf9a3e8999eca6089864568093aea` | Test-only Ruby `BulkImport` fabricator simplification; no matching native Ruby model or fabricator exists. |
| Mastodon | `ffbb3e4e964feb1f05f26638c79639197fac0710` | Terser 5.51.3 is relevant to the FE build: the Rollup terser plugin currently resolves 5.51.2. Defer the lock update until its one-week package age gate clears and the build is qualified. |
| Mastodon | `38fed42d584cdfa059d02f1ec7bbf81a6f01c739` | Scroll behavior is scoped to Mastodon's textarea wrapper. Native compose uses a contenteditable editor without that scroll wrapper, so the CSS change has no direct target. |
| Mastodon | `2cb09126f29cfc97f9b50c415f3aab753bc5c49f` | Reverts `@formatjs/unplugin`; the native FE does not depend on this package. |
| Mastodon | `b2228ee77a76a26c29f694e4bfbb22e7b3a61d26` | Type-fest 6 is a major-version update. Native FE uses `PartialDeep` from type-fest 5.10.0; defer cross-major qualification until the package age gate clears. |
| Mastodon | `47c3a7dafa52551850756744e189beb447fc2c48` | Removes stale Rails preference controls and their event handlers. The native FE has no server-side default-posting settings form with those controls. |
| Mastodon | `a0a06e1e1ca19dbf9e91fe4e7e4f4b939fc411f7` | Adds missing-contact placeholders to Mastodon's About view. Native About renders configured pages and does not render contact-account or email fields. |
| Mastodon | `142b71643a1cab6d55e2c166e2ac6186922d4689` | FFmpeg 9.1 is a Docker build argument; the native BE runs as a systemd service and does not build this Docker image. |
| Mastodon | `d601964ac2eb4c0b423dba96283c25ac26dd8b76` | Removes Mastodon-only account, timeline, attachment, and global SCSS rules; no matching native selectors were found. |
| Mastodon | `e7e03531aae3ba7efb20bdee9070b4228491fb7e` | ESLint JSDoc 65.5.0 is a same-major native FE lint update; native locks 65.4.5. Defer until the npm age gate clears on 2026-11-26 07:22 UTC, then qualify lint. |
| Mastodon | `d811122ce923cafd5eb9578717ecb55599df71a5` | Crowdin sync adds Mastodon-specific labels and changes server translations. Checked new client message IDs against native source; no corresponding message IDs or features need translation. |
| Mastodon | `a6ada47f4889a0c39dbe87914c26d875d858ba2e` | Updates `postcss-preset-env`; this package is absent from the native FE manifest and lockfile. |
| Mastodon | `7913777c6f4b6745cf2316e773814b04a556f6bb` | Test-only fix to Mastodon's Rails `html_classes` helper spec; native BE has no equivalent helper or `User.last` test-fixture pattern. |

The prior Mastodon interval had 30 reviewed commits; the five-commit head
extension below brings it to 35. Cumulative counts are 1,981 scoped commits,
311 reviewed, 31 implemented, and 1,670 without a matched review receipt. Discourse core's 877 non-ActivityPub commits
remain excluded; its three ActivityPub commits remain in scope.


## Mastodon current-head extension, 2026-11-23

The recorded Mastodon head `8283adad02327ef32bd29ffd3862a462caafc61f` was
compared with current `main`, `fe9d1508663a3394ef28ad60afe80cc7fb04ac71`.
The five intervening commits were patch-reviewed against the native BE and FE.
None has a direct native source or dependency target. Pleroma `develop` remains
at the recorded head `8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6`, so it adds no
new commits in this refresh.

| Project | Commit | Review disposition |
| --- | --- | --- |
| Mastodon | `d8e80c1ba7f8345bc34175a594306f6f39a615dc` | Removes Mastodon's Rails profile update action. The native editor updates profiles through `/api/v1/accounts/update_credentials`; no matching Rails route exists. |
| Mastodon | `9286733c4ff52683c34cbfbb02cb760cd63d1165` | Removes Rails create and destroy actions for featured tags. Native profile settings use API operations and do not expose these server-rendered actions. |
| Mastodon | `acb36a0014e0bc6e194392e6d8d7c97722dc40b8` | Fixes a Mastodon admin privacy check for custom S3 endpoints. The native BE has no equivalent bucket-listing privacy check or `s3_endpoint` path; both live nodes use replicated local media. |
| Mastodon | `6e1f695be65f2132db852fc58bd8a9fb33541d3a` | Replaces Mastodon's Rails system-check dashboard with pending server-check counts. The native readiness endpoint and admin API have separate roles and no matching Rails system-check subsystem. |
| Mastodon | `fe9d1508663a3394ef28ad60afe80cc7fb04ac71` | Fixes date formatting in Mastodon's server-rendered Terms of Service admin page. Native Terms of Service content is static instance content; the FE has no matching `.formatted` HTML bootstrap. Calendar-day labels already use an explicit UTC date path. |

All five current-head commits are reviewed. No FE or BE source change was
required for this extension.

## Pleroma #8021 production closeout, 2026-11-24 UTC

- Pleroma merge `c2bdfb6a34756383112618f001f647f0fd3a935c` is adapted in
  canonical BE and deployed to social-b first, then social-a. No FE behavior
  matched the upstream change, so no FE source or build was changed.
- The first attempt, `uf-upstream-20261124-pleroma8021-r1`, rolled back after a
  line-ending difference in its manifest. Its scoped rollback evidence is
  preserved. The corrected `r2` overlay SHA-256 is
  `3cd3b0bb6bc9afd283832e4cd06f411138243814b49ca29d5f4f104766500a6b`; the
  canonical and both live manifest SHA-256 values are
  `216e52b46a84bbc5aa77993a6a03bc10268d713e038c7e41dbb4f0c265389041`.
  Both r2 deployment receipts say `verified`.
- Production `mix compile --warnings-as-errors` and the runtime check passed on
  both nodes. The four focused test files passed 116 tests in CT141 r73. No
  migrations or user-visible writes occurred.
- social-b started at `2026-11-24T04:26:13Z`; social-a started at
  `2026-11-24T04:31:38Z`. Both services are active with zero systemd restarts.
  Direct `/healthz` and `/readyz` return 200; readiness identifies the correct
  node, two connected nodes, healthy database, replicated media, and no drain.
  Each journal has zero warning or error entries since that node's start.
- PostgreSQL 18 remains writable on social-a. The social-b physical slot is
  active and reserved, and replication is streaming asynchronously. The final
  measured replay lag was about 2.6 ms.
- The FE artifacts on both nodes remain equal to their pre-release baseline;
  `index.html` SHA-256 is
  `31622baa4b0f1edbcac9210bedb67bd4bd8121a0ef3f9477ec69c87e33c1918a`.
  Public root and instance APIs, a known public status JSON response, and the
  local profile HTML with its ActivityPub alternate link passed on both nodes.
- Limitation: the known status HTML route redirects from `/notice/{id}` to
  `/objects/{uuid}` and back on both nodes, including through the public host.
  Its JSON API response and the profile HTML work. The redirect loop is not in
  the deployed paths, so no unrelated routing change was included.
- Remote r1 and r2 staging files were removed from both nodes after evidence
  capture. The r1 rollback archive on social-b and r2 rollback archives on both nodes remain under
  `/var/backups/unfathomably/uf-upstream-20261124-pleroma8021-r1` and
  `/var/backups/unfathomably/uf-upstream-20261124-pleroma8021-r2`.

Current cumulative review counts are 1,981 scoped commits, 311 reviewed, 31
implemented, and 1,670 without a matched review receipt. Discourse core's 877
non-ActivityPub commits remain excluded; its three ActivityPub commits remain
in scope.

## Pleroma follow-up: three commits, 2026-11-24 UTC

- [Pleroma #8069](https://git.pleroma.social/pleroma/pleroma/pulls/8069),
  merge `cf6b709685ce6eb96693208eb741f547aafdd741`, is adapted in canonical
  BE. Missing, empty, and generic MIME declarations now fall back to a valid
  `mimeType`, a safe image/audio/video URL extension, or the ActivityPub
  `Image`, `Audio`, or `Video` type. URL alternatives inherit the resolved
  parent type when their own type is unknown. Non-media extension guesses are
  ignored. No FE source change is needed because existing render paths consume
  the normalized attachment type.
- [Pleroma #8071](https://git.pleroma.social/pleroma/pleroma/pulls/8071),
  merge `d43d2016618ffa9e40b4dc4616d2cd3578c56924`, was reviewed and not
  adapted. The native BE has no `SearchWindowTokensMigrator` or matching
  `objects_fts` token-rebuild announcement path.
- [Pleroma #8065](https://git.pleroma.social/pleroma/pleroma/pulls/8065),
  merge `fd9bcb631f04d3882ba57ca870e881a702531f52`, was reviewed and not
  adopted as a default filter. Its pure Elixir parser reads and rebuilds the
  whole video in memory and scans unbounded atom counts; this BE permits
  configured upload sizes, so safe adoption needs bounded or streaming parsing.

Current cumulative review counts are 1,981 scoped commits, 314 reviewed, 32
implemented, and 1,667 without a matched review receipt. Discourse core's 877
non-ActivityPub commits remain excluded; its three ActivityPub commits remain
in scope.

## Pleroma #8069 qualification and deployment

- Isolated Linux qualification r76 passed formatting, warnings-as-errors
  compilation, and all 16 attachment validator tests. Cleanup receipts confirm
  restoration of the prior validator, test, and Cowlib build artifacts.
- Deployed the three-file overlay to social-b first, then social-a. Production
  warnings-as-errors compilation, runtime checks, and full deployable-source
  manifest comparisons passed on both nodes. The current manifest SHA-256 is
  `24f3100b853607cd97b167bb485f1e62453f4058084e3a7f4a522f0bbc1d3600`.
- social-b started at `2026-11-24T06:23:39Z`; social-a started at
  `2026-11-24T06:26:47Z`. Both services are active with zero restarts, direct
  health and readiness passing, `connected_nodes: 2`, healthy database access,
  writable replicated media, and cleared drain state. PostgreSQL remains
  writable on social-a with the `social_b` slot active and streaming; final
  replay lag was about 2.6 ms.
- The deployed overlay SHA-256 is
  `d9b51a63438132d90ae5e3673af6c2a1ea0ffe35b7477427fae099c4ec24903e`.
  Scoped rollback archives remain under
  `/var/backups/unfathomably/uf-upstream-20261124-pleroma8069-r77/` on both
  nodes. Post-start journals contain no warning entries, and production compile
  logs contain no warning or error lines.
- No migration or user-visible write was needed. The FE source and deployed FE
  assets were not changed: the BE now supplies a normalized attachment type,
  which existing FE rendering already consumes. This adaptation is BE-only.
- Matrix totals remain 1,981 in-scope commits, 314 reviewed, 32 implemented,
  and 1,667 without a matched review receipt. Discourse core's 877
  non-ActivityPub commits remain excluded.

## Information yield by project

Using implemented upstream commits as the direct adoption signal, Pleroma
contributed the most actionable material by count (21) and rate (21 of 33,
63.6%). Fedify follows by count with 8 of 20 (40.0%). Discourse ActivityPub
has 1 of 3 (33.3%) in a much smaller cohort, Mbin has 3 of 14 (21.4%), and
Gancio has 6 of 38 (15.8%). Mastodon has 1 of 60 (1.7%). Bonfire, BookWyrm,
NodeBB, and Pixelfed have no direct implementation receipts in the reviewed
cohorts. Adoption counts describe native changes prompted by these upstream
commits, not overall project quality or the value of commits that remain
unreviewed.

## Fedify security policy commit, 2026-11-24

- [Fedify's security policy update](https://github.com/fedify-dev/fedify/commit/9cdc2d31d45bdb14a1a4b53a4e789ad04fb3b6c3) changes only `SECURITY.md`. It clarifies support for the latest two minor versions, severity-based fixes for older versions, a typical 48-72 hour embargo, and private advance notices.
- The native BE `SECURITY.md` already defines its supported release line, private reporting route, and coordinated notices. The Fedify-specific version promise and exact embargo/channel terms were not imported because those would set policy commitments that are not established for this project. No BE/FE source adaptation applies.
- This adds one documented review and no implementation. Current totals: 1,981 in scope, 315 reviewed, 32 implemented, and 1,666 without a matched review receipt. Fedify is 499 total / 9 reviewed / 2 implemented / 490 without a matched receipt.

## Fedify NodeInfo DNS bound, 2026-11-24

- [Fedify's NodeInfo DNS-capacity fix](https://github.com/fedify-dev/fedify/commit/6c46f8b3e915a328f1477343ad428f57e6be6296) serializes Node.js `dns.lookup()` calls because cancellation cannot stop a running libuv lookup; queued callers can cancel before consuming a slot. The patch also checks that an aborted active lookup keeps its slot until the OS lookup settles.
- Native NodeInfo refreshes already coalesce by host, remember successful metadata for a day and failed probes for six hours, use public-only requests, and cap each document at 1 MiB. OTP 29.1.1's native resolver uses a separate `inet_gethost` worker pool (default four workers) and cancels timed-out work through that helper; on Linux the helper can kill and restart a worker. The HTTP federation pool's 75 active and 20 waiting limits do not cover DNS preflight, but the shared-libuv failure itself does not transfer, so this review did not add another global DNS queue.
- This adds one documented review and no implementation. Current totals: 1,981 in scope, 316 reviewed, 32 implemented, and 1,665 without a matched review receipt. Fedify is 499 total / 10 reviewed / 2 implemented / 489 without a matched receipt.

## Fedify embedded-object origin check, 2026-11-24

- [Fedify's embedded-object origin fix](https://github.com/fedify-dev/fedify/commit/77a69cb6e24bf588dee0405b2067e281ed9bc5ce) makes generated vocabulary accessors re-check a decoded child object's origin even when its parent has no ID. It also indexes trust overrides by each plural item instead of reusing item zero, and keeps diagnostics safe for anonymous parents.
- The native BE parses ActivityPub into maps and validates by activity type. Standard Create validation checks that the object ID and actor have the same domain; custom activities require an ID and validate the activity origin. There is no generated JSON-LD property accessor or cached child decoder matching Fedify's affected path, so no direct code change was applied.
- This adds one documented review and no implementation. Current totals: 1,981 in scope, 317 reviewed, 32 implemented, and 1,664 without a matched review receipt. Fedify is 499 total / 11 reviewed / 2 implemented / 488 without a matched receipt.

## Fedify NodeInfo deadline and redirect history, 2026-11-24

- [Fedify's NodeInfo deadline](https://github.com/fedify-dev/fedify/commit/93cfcbd94a52b613b9eef86ba2972001a0fa2b67) applies one ten-second limit across discovery, redirects, and response reads. The native BE now runs both NodeInfo requests and their redirects inside one `Pleroma.HTTP.DocumentBudget`, with a ten-second total deadline and the existing 1 MiB per-document cap. Implemented in `lib/pleroma/instances/instance.ex`.
- [Fedify's caller cancellation change](https://github.com/fedify-dev/fedify/commit/fff443381735386cb923ea72f1380d69626865ca) carries caller cancellation through fetch and body work. The BE's existing `BoundedLookup` monitors the caller and stops its owned worker; routing NodeInfo through the shared document boundary gives this probe the same caller-lifetime behavior. Implemented through the NodeInfo transport change above.
- [Fedify's redirect-loop fix](https://github.com/fedify-dev/fedify/commit/a361afa6031eabedd09de502dbfdeb02c94962c2) detects revisits after closing a redirect response and normalizes URL keys without fragments. The existing `DocumentBudget` already tracks normalized, fragment-free URLs; sharing its history across the advertised NodeInfo URL and redirects now catches loops spanning both stages. A focused test covers a fragment-only loop. Implemented in the native BE.
- [Fedify's two-slot DNS adjustment](https://github.com/fedify-dev/fedify/commit/3c7ab1676773c53740c67b72885391024d5ad277) increases Node.js lookup concurrency from one to two to preserve progress beside a stalled libuv lookup. OTP 29's native resolver uses its own bounded helper pool and timeout/cancellation path, so this Node.js-specific slot setting was not copied into the BE.
- This adds four documented reviews and three implementations. Current totals: 1,981 in scope, 321 reviewed, 35 implemented, and 1,660 without a matched review receipt. Fedify is 499 total / 15 reviewed / 5 implemented / 484 without a matched receipt.

## Fedify NodeInfo isolated qualification, 2026-11-24

- CT141 r78 passed the focused format check, `mix compile --warnings-as-errors`, and the instance test file (29 tests passed).
- Cleanup verified restoration of the original instance source, test, and four Cowlib build artifacts. No containers or Docker volumes remain.
- Test boot reported the isolated image's missing TzWorld timezone data; ExUnit passed. The final `os_mon` port-close messages occurred during runner shutdown.
- The production rollout completed; evidence is recorded in the following section.

## Fedify NodeInfo deployment, 2026-11-24

- Release `uf-upstream-20261124-nodeinfo-r78` deployed social-b first at `2026-11-24T08:20:36Z`, then social-a at `2026-11-24T08:23:38Z`. Each node passed production `mix compile --warnings-as-errors` and the runtime HTML selector check. The canonical deployable-source manifest SHA-256 is `4e5e7cbabfdde3f89fc6181a181e26e6317a082049d8287f2124494444040716`; the changed-file pins and full manifest match on both nodes.
- Both services are active with zero restarts. Direct `/healthz` and `/readyz` pass; each readiness payload reports `connected_nodes: 2`, healthy database access, cleared drain state, and writable replicated media. Production warning/error journal captures contain no entries. No migration or user-visible write occurred.
- PostgreSQL remains writable on social-a. The `social_b` physical slot is active with `reserved` WAL status; replication is streaming asynchronously and sampled replay lag was about 3.2 ms.
- Public `/` returned HTTP 200, `/api/v1/instance` and a known status JSON read passed, and the same status HTML and local profile HTML passed directly on both nodes. The profile includes its ActivityPub alternate link. The SPA entry `/packs/index-S8V7nE3-.js` returned HTTP 200 from both nodes and the public endpoint.
- Frontend assets were not changed. Both nodes still serve `index.html` SHA-256 `0545683b70045448b7719772b586d9ffd0e1337269395ba3a9d64a056afe38a1` and `sw.js` SHA-256 `77edc484e9c456464f042b0ac1b788a3f6705084afd9fac9717a80a04a55bb28`. NodeInfo retrieval belongs to the BE; the FE only classifies the metadata.
- The production stage directories were removed after verification. Scoped rollback archives and deployment receipts remain under `/var/backups/unfathomably/uf-upstream-20261124-nodeinfo-r78/` on both nodes.

## Fedify backfill trust-boundary notes, 2026-11-24

- [Fedify commit `3d390ceaf0a3f02c354df054cf85c656eca5a572`](https://github.com/fedify-dev/fedify/commit/3d390ceaf0a3f02c354df054cf85c656eca5a572) clarifies that vocabulary accessors validate decoded objects but trust objects assembled through constructors, documents exact-ID matching for opaque IRIs, and notes an `ap://` gateway-ID exception on branches with FEP-ef61 support. Its runtime diff is comment-only.
- The native ActivityPub outbox backfill does not use Fedify's JSON-LD loader or vocabulary accessors. It restricts fetched collection and item references to the actor's HTTP(S) origin, then queues each item through the ordinary remote-fetch and validation path. Native ATProto DIDs are separate identities, not accepted ActivityPub object IDs. No native source change applies.
- This adds one documented review and no implementation. Current totals: 1,981 in scope, 322 reviewed, 35 implemented, and 1,659 without a matched review receipt. Fedify is 499 total / 16 reviewed / 5 implemented / 483 without a matched receipt.

## Fedify NodeInfo CLI timeout, 2026-11-24

- [Fedify commit `2422db7a553dfddda3172d7db1f0592a7e3e3946`](https://github.com/fedify-dev/fedify/commit/2422db7a553dfddda3172d7db1f0592a7e3e3946) adds a CLI-configurable NodeInfo deadline, abort signal, and a distinct timeout diagnostic. The native BE has no Fedify CLI; its NodeInfo lookup already uses one ten-second `DocumentBudget` across discovery, redirects, and reads, including caller cancellation. No additional code change applies.
- [Fedify commit `a74668c82a21dbc7c56c6badf9c2d2b4f2b7e943`](https://github.com/fedify-dev/fedify/commit/a74668c82a21dbc7c56c6badf9c2d2b4f2b7e943) restores the CLI's default timeout binding and rejects a zero-second timeout. This is also CLI-only; the native BE uses a fixed positive ten-second limit and exposes no zero-timeout option.
- These add two documented reviews and no further implementation. Current totals: 1,981 in scope, 324 reviewed, 35 implemented, and 1,657 without a matched review receipt. Fedify is 499 total / 18 reviewed / 5 implemented / 481 without a matched receipt.

## Fedify outbound ActivityPub delivery deadline, 2026-11-24

- [Fedify's outbound deadline fix](https://github.com/fedify-dev/fedify/commit/5b398289e4a5c2b1720522419ee4106c339a66d1) carries one 30-second deadline through signed delivery, signature fallback, redirects, body reads, and cleanup. Re-audit showed the native publisher had a budget for each `RemoteDocument.post/4` call, but RFC 9421 fallback and a closed-connection retry could start a fresh budget.
- [Fedify's bounded signature preference lookup](https://github.com/fedify-dev/fedify/commit/290742bd6f5fe7a2d099fab06cb39390f9d31235) prevents preference storage and error-body reads from outliving the deadline. The native publisher now performs preference lookup inside the bounded attempt and shares the same deadline across fallback and retry.
- [Fedify's response status retention](https://github.com/fedify-dev/fedify/commit/52e513e01b7fd65d7b6b8737d5f824b0c98c1e96) keeps the received status when the response body times out. The native Gun adapter cancels the incomplete stream and returns the status with a timeout marker; publisher cache actions are applied only after the HTTP attempt has completed.
- Linux qualification on CT141 passed formatter checks, warnings-as-errors compilation, and 67 focused tests. The frontend has no corresponding outbound delivery path, so no FE source change applies.
- This adds two documented reviews because the first commit was already counted, and three implementation receipts including its corrected disposition. Current totals: 1,981 in scope, 326 reviewed, 38 implemented, and 1,655 without a matched review receipt. Fedify is 499 total / 20 reviewed / 8 implemented / 479 without a matched receipt. The social-a/social-b deployment receipt appears below.


## Fedify outbound ActivityPub delivery deployment, 2026-11-24

- Release `uf-upstream-20261124-fedify-delivery-r79` deployed social-b first at
  `2026-11-24T10:38:27Z`, then social-a at `2026-11-24T10:40:24Z`. Each node
  passed production `mix compile --warnings-as-errors`, the runtime check, and
  readiness checks before the rollout advanced.
- The three-file overlay SHA-256 is
  `72b00bfb51891ef3f3111d25314c5257ea163702672097f2dc1a3c9ef613322e`. The
  complete deployable-source manifest covers 1,857 paths and matches canonical
  BE and both nodes at `45e152c65a60b9f03da7d39f1957da5c049eb808c373a97eed664bdf232f1be4`.
  Changed source hashes are CHANGELOG
  `4f004afbfbb5faf8704239f22cf2fa2f6dc0b18acd90a7b5749887db2428a6a3`, Gun
  adapter `7715fcc0cdf553006b62bcf64c9667ec04c24f08a45d5c28de2e382ba7d730b1`,
  and publisher
  `8c60e761d8d0f7e479e6730419f60eb7a21213cc6892e6fbb5df2c5a395c7493`.
- Both services are active with `NRestarts=0`, correct node IDs, two connected
  application nodes, healthy database and cache checks, writable replicated
  media, and clear drain state. Direct and public health checks pass. Production
  compile and runtime logs contain no warning or error matches; post-start
  warning journals contain no entries.
- The public instance API, local profile HTML with its ActivityPub
  alternate link, a public status JSON read, and the same status HTML all passed
  directly on both nodes. Both still serve FE `instance/static/index.html` with
  SHA-256 `31622baa4b0f1edbcac9210bedb67bd4bd8121a0ef3f9477ec69c87e33c1918a`.
  No frontend source or artifact change applies to outbound server delivery.
- PostgreSQL remains writable on social-a; social-b streams asynchronously
  through active `social_b` slot (`reserved`). Observed replay lag was about
  5.964 ms. No migration or user-visible write occurred.
- Scoped rollback archives remain under
  `/var/backups/unfathomably/uf-upstream-20261124-fedify-delivery-r79/` on both
  nodes. Exact task staging and temporary helpers were removed after final
  readiness checks.
- Current matrix totals are 1,981 in-scope commits, 326 reviewed, 38
  implemented, and 1,655 without a matched review receipt. Fedify is 499 / 20 /
  8 / 479. Pleroma continues to lead direct adoption at 19 of 30 reviewed
  commits (63.3%), with Fedify next at 8 of 20 (40.0%).

## Pleroma signature freshness and client rate limits, 2026-11-24

- [Pleroma #8033](https://git.pleroma.social/pleroma/pleroma/pulls/8033)
  requires signed and fresh `Date` or `(created)` values, signed body digests,
  and exactly one `Date` header. The native BE already checks signed time,
  freshness, body digest, and singular `Date`; its age window is 12 hours with
  five minutes of clock skew, compared with Pleroma's 2-hour age and 1-hour
  skew defaults. No adaptation was made; changing the existing federation
  window needs compatibility qualification.
- [Pleroma #8042](https://git.pleroma.social/pleroma/pleroma/pulls/8042)
  adds a shared per-user `statuses_actions` limit to ActivityPub C2S outbox
  posts and combines it with a per-status emoji-reaction bucket. It does not
  limit media uploads. The native BE had no equivalent limits, so matching
  rate limits were added through its controller plugs and existing limiter.
  The final upstream revision retains the existing status-ID key behavior;
  no Mastodon status-action plugs were copied.
- CT141 Linux qualification passed formatting, warnings-as-errors compilation,
  and 142 focused controller tests. No migration or FE source change applies.
- Release `uf-upstream-20261124-pleroma8042-r80b` deployed social-b at
  `2026-11-24T12:33:32Z`, then social-a at `2026-11-24T12:38:37Z`. Both nodes
  passed production compilation, runtime and readiness checks, with zero
  restarts and two connected nodes. The full 1,857-path source manifest matches
  canonical BE at SHA-256
  `3d58671a0f6fc0fde056882875d03868816f3a2628acedb6bb654f752f7fc553`; the
  three runtime-file compile/runtime logs had no warning or error matches.
  The post-start warning-journal captures contain only `-- No entries --` on
  both nodes. Existing public profile and status reads passed; no user-visible
  write occurred.
- The FE `index.html` and `sw.js` hashes match the prior live artifact on both
  nodes. No frontend change applies to these backend rate limits.
- Current totals: 1,981 in scope, 328 reviewed, 39 implemented, and 1,653
  without matched review receipts. Pleroma is 217 / 32 / 20 / 185 and leads
  direct adoption at 20 of 32 (62.5%); Fedify follows at 8 of 20 (40.0%).

## Pleroma #8059 current OAuth session, 2026-11-24

- [Pleroma #8059](https://git.pleroma.social/pleroma/pleroma/commit/ab8fae0b94c5b7695d6d94adf6697216b96363e5)
  marks the token used for the current settings request and returns the token's
  last-active time. The native BE now identifies the current OAuth token in
  its token view and returns the normalized UTC activity timestamp. The FE
  prefers that explicit marker and keeps its token-ID inference for older BE
  responses.
- The BE change is in the token controller and view; the FE change is in the
  security token record and authorized-token list. Focused BE tests verify the
  current and non-current token values and null activity state. No migration
  is required.
- BE formatter, warnings-as-errors compilation, and nine focused controller
  tests passed. FE `yarn check` and `yarn build` passed. The test boot logged
  the known missing TzWorld data notice; compilation emitted no warning or
  error.
- BE release `uf-upstream-20261124-pleroma8059-r81` is live on social-b and
  social-a. Both production source manifests matched canonical BE at SHA-256
  `78ae174f86ef2a135158d79733a005eede31a8471893712428f90e6e6c02b776`.
  After the FE rollout, both live nodes also matched canonical SHA-256 values
  for CHANGELOG (`81b76f761e1377aba349a7ae18ec1a91c501131a7091c265614b701c98d0297b`),
  the token controller (`b24788d189a3fcb99dcebf55c350d1040bdb2845276c671a539dd26e642509d1`),
  and token view (`364569e66aa59da41ff8002b84d003168fa9918e90f1d3abf9fc35ad5495c3d4`).
  BE temporary staging and helper files were removed after the stored rollback
  archives passed checksum verification; those backups remain under
  `/var/backups/unfathomably/uf-upstream-20261124-pleroma8059-r81/` on both
  nodes.
  FE release `uf-upstream-20261124-pleroma8059-r81-fe` installed the same
  1,982-file artifact on both nodes; its archive SHA-256 is
  `bd4fb4b0dab2862b0e8f91a252c65de3bc35b8b0d865d822d95e8cc5acf64f82` and
  manifest SHA-256 is
  `2b4160f089a3a0c9670c4525bea853ba6ac1fcc741b1e453b6587ddf5fa38c73`.
- Direct disk manifest checks pass on both nodes. The root and sign-in routes,
  seven representative assets, and the instance API pass over HTTP on social-a,
  social-b, and the public site. Both nodes are ready with two connected
  application nodes; public health reports `alive`. The BE services remained
  active with zero restarts during the FE rollout. No migration ran.
- Drain-time logs contain 175 expected readiness 503 notices on social-b and
  161 on social-a, with zero other warning, error, HTTP 5xx, static miss, or
  controller-exception matches. Scoped rollback archives remain under
  `/var/backups/unfathomably/uf-upstream-20261124-pleroma8059-r81-fe/` on both
  nodes; their 266-file backups, including 262 source maps, passed checksum
  verification. Candidate trees and temporary upload helpers were removed
  after the final on-disk manifest and readiness checks.
- This adds one review and one implementation. Current totals are 1,981 in
  scope, 329 reviewed, 40 implemented, and 1,652 without a matched review
  receipt. Pleroma is 217 / 33 / 21 / 184 and leads direct adoption at 21 of 33
  (63.6%); Fedify follows at 8 of 20 (40.0%).

## Pleroma #8061 OAuth token activity, 2026-11-24

- Reviewed merge commit
  [`7d6c533ac0149e3a28633e2248a44be738f53261`](https://git.pleroma.social/pleroma/pleroma/commit/7d6c533ac0149e3a28633e2248a44be738f53261).
- Account-owned token activity is already implemented alongside the #8059
  current-session view. The BE throttles activity writes to hourly intervals,
  rechecks the row during a conditional write for A/B concurrency, avoids
  touching `updated_at`, and lets authentication continue if tracking storage
  fails. The FE exposes the timestamp in the account session list.
- App-only client-credentials tokens do not appear in the account token list
  and have no current session-management consumer. They remain untracked; no
  additional writes or code changes were warranted.
- Canonical BE and both production source trees match for `token.ex`
  (`98f2c325e0f8d75eed08efb64f0d39e1a797994f6333028eb41b5b4eb8354862`),
  `o_auth_plug.ex`
  (`64f036a2e61141dc1a5278b24162c3325ad6d6a9031d96ddcf92bcdf23648c43`), and
  migration `20261123180000_add_oauth_token_last_active.exs`
  (`6fef582d5e584e5f4239e3f72f6723beb1560cad51b2ebdadd8ad74db16b4879`). Both
  services are active and both direct `/readyz` checks report the expected
  node, version `3.9.0+unfathomably-be`, healthy database/cache, replicated
  media, and two connected nodes.
- This adds one reviewed commit and no new implementation receipt. Current
  scope is 1,981 commits: 330 reviewed, 40 implemented, and 1,651 without a
  matched review receipt. Pleroma is 217 / 34 / 21 / 183 and leads direct
  adoption at 21 of 34 (61.8%); Fedify follows at 8 of 20 (40.0%).

## Pleroma #8034 actor-boundary validation, 2026-11-24

- Reviewed merge commit
  [`ecd20c75872764ef48fd800a5ab84a5554ee124c`](https://git.pleroma.social/pleroma/pleroma/commit/ecd20c75872764ef48fd800a5ab84a5554ee124c).
  It binds fetched object IDs to their final URL, permits a constrained same-host
  canonical refetch, and checks actor-owned endpoints against the actor host.
- The canonical BE already had a safer actor fallback and stronger canonical
  actor-key conflict handling. Those behaviors remain intact. The adaptation
  adds same-host containment checks, accepts a refetched object only when its
  ID and actor still match, and validates remote actor profiles before import
  or Update side effects. Six source files changed, including the changelog and
  a new actor user validator. No FE behavior applies to this federation-ingress
  change.
- Isolated CT141 qualification passed formatting, warnings-as-errors
  compilation, and 25 focused tests; 48 unrelated tests were excluded. No
  production migration or user-visible write occurred.
- Release `uf-upstream-20261124-pleroma8034-r82` deployed social-b at
  `2026-11-24T17:32:34Z`, then social-a at `2026-11-24T17:35:19Z`. Both
  production compiles and runtime checks passed. Both nodes are active with
  zero restarts, two connected nodes, and ready database and replicated media.
  Their 1,858-path manifests match canonical BE at SHA-256
  `ea90669e0d7a14c91edb2a1c1aed54a9b5fa87e75217acdeccd21c4e95f218c3`.
  Compile and runtime logs have no warning/error matches; both post-start
  warning journals contain only `-- No entries --`.
- Direct API, profile HTML and status HTML reads passed on both nodes; the
  status route returned HTTP 200. Replication is streaming with the `social_b`
  slot active and about 2 ms replay lag. Five soak samples over two minutes
  kept both nodes ready and public health alive.
- No FE source change was applicable. Both nodes retained the same deployed
  FE `index.html` hash
  `76e140d7bbbab4b7898ef3963fd086ed0d956e46ce1869037d6ce8cfc5402cff` and
  `sw.js` hash
  `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`.
  Scoped rollback archives remain under
  `/var/backups/unfathomably/uf-upstream-20261124-pleroma8034-r82/` on both
  nodes; task-owned release staging was removed after verification.
- This adds one review and one implementation. Current totals are 1,981 in
  scope, 331 reviewed, 41 implemented, and 1,650 without a matched review
  receipt. Pleroma is 217 / 35 / 22 / 182 and leads direct adoption at 22 of 35
  (62.9%); Fedify follows at 8 of 20 (40.0%).

## Pleroma #8062 status repeat rendering, 2026-11-24

- Reviewed merge commit
  [`750047fd12dcc16cc9f78257dd6a2fb8f538c40d`](https://git.pleroma.social/pleroma/commit/750047fd12dcc16cc9f78257dd6a2fb8f538c40d).
  It skips an Announce when its referenced status cannot be rendered, avoiding
  empty reblog shells.
- Canonical BE already has the stronger equivalent in `StatusView`: it requires
  a cached non-Tombstone object, a resolved actor, a surviving parent activity,
  reader visibility, and a successful nested status render before returning a
  boost. Otherwise it returns `nil`; it does not fetch remotely from the stream
  renderer. `test/pleroma/web/mastodon_api/streaming_object_race_test.exs`
  covers a deleted parent activity and confirms no empty status is emitted.
- No BE or FE source change was needed, and no new build, test run, or rollout
  was performed. This adds one review and no new implementation receipt.
  Current totals are 1,981 in scope, 332 reviewed, 41 implemented, and 1,649
  without a matched review receipt. Pleroma is 217 / 36 / 22 / 181 and leads
  direct adoption at 22 of 36 (61.1%); Fedify follows at 8 of 20 (40.0%).

## Pleroma #8046 literal MRF domain rules, 2026-11-24

- Reviewed merge commit
  [`0157ade4d320f154c395ae6e3cf2dbc1495c819a`](https://git.pleroma.social/pleroma/commit/0157ade4d320f154c395ae6e3cf2dbc1495c819a).
  Upstream treats configured host text literally, reserves syntax for a leading
  `*.`, and reduces the wildcard group to an optional any-subdomain match.
- The native MRF matcher had interpolated configured host text directly into a
  regex. The adaptation keeps native IDNA normalization, escapes the host text,
  and recognizes only the leading wildcard. Invalid wildcard syntax now becomes
  a nonmatching literal instead of an invalid regex. Tests cover literal dots,
  multi-label wildcard behavior, and malformed regex punctuation. The changelog
  records the hardening.
- `mix format --check-formatted` and Git whitespace checks passed. The focused
  ExUnit file was updated and hash-pinned but not run: the Windows test setup
  lacks a usable Argon2 native build, and isolated CT141 has no Elixir toolchain.
  Both production nodes passed `mix compile --warnings-as-errors` and the
  production runtime check after applying the overlay.
- Release `uf-upstream-20261124-pleroma8046-r83` deployed social-b at
  `2026-11-24T18:39:02Z`, then social-a at `2026-11-24T18:42:24Z`, without a
  migration. Both 1,858-path source manifests match canonical BE at SHA-256
  `90d9a15cf85b9615b02bf3ac45850ac9e391e755294d7080efd0f6c177220a1d`.
  Compile/runtime warning and error matches are zero; both warning journals
  contain only `-- No entries --`. Read-only API and status HTML checks passed
  on both nodes. Five readiness samples over 120 seconds passed on both nodes;
  the standby streamed with the `social_b` slot active and about 7 ms replay lag.
- No FE source change applied. Both nodes retained FE `index.html` SHA-256
  `76e140d7bbbab4b7898ef3963fd086ed0d956e46ce1869037d6ce8cfc5402cff` and
  service-worker SHA-256
  `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`.
  Temporary staging was removed after verification; both per-node rollback
  archives remain and passed checksum verification.
- This adds one review and one implementation. Current totals are 1,981 in
  scope, 333 reviewed, 42 implemented, and 1,648 without a matched review
  receipt. Pleroma is 217 / 37 / 23 / 180 and leads direct adoption at 23 of 37
  (62.2%); Fedify follows at 8 of 20 (40.0%).

## Pleroma #8031 remote search resolution, 2026-11-24

- Reviewed merge commit
  [`240bc1be1f0b00098994e03feb73e68f250ba8d0`](https://git.pleroma.social/pleroma/commit/240bc1be1f0b00098994e03feb73e68f250ba8d0).
  It limits remote status fetches from search to explicit `resolve=true`
  requests on the first page and follows the instance's anonymous local-content
  policy.
- Native API search already carries `resolve` and `offset`, but the PostgreSQL
  and Meilisearch paths fetched URL-shaped queries without checking either.
  `DatabaseSearch.maybe_fetch/4` now gates both paths on explicit resolution,
  offset zero, and the configured anonymous-search policy. Unknown policy values
  fail closed. The canonical FE search action already sends `resolve=true`,
  and its continuation links preserve that query option, so no FE source change
  applies.
- Updated the existing remote-status search case to request resolution and
  added coverage for default/disabled resolution, later-page requests, and
  anonymous requests. Formatting and whitespace checks passed. Focused ExUnit
  was not run because this Windows test setup cannot build its locked Argon2 NIF.
- The first R84 rollout stopped on a CRLF manifest mismatch before compilation;
  its guard restored social-b to the R83 source, and rollback compile/runtime,
  source pins, and readiness passed. That rollback archive remains retained.
  R85 used LF manifests and deployed social-b at 19:13:39 UTC, then social-a at
  19:16:12 UTC, without a migration. Both 1,858-path source manifests match
  canonical SHA-256
  `4dc976eec5829f67cb6b798bce899ec8d50126515718cfb8c527b0b266e07d97`.
  Both nodes are active with zero restarts and passed readiness, read-only API
  and status HTML checks, production compile/runtime checks, and five readiness
  samples over 120 seconds. Compile/runtime warning and error matches are zero.
  PostgreSQL remains streaming with the active `social_b` slot and replay lag
  below 30 ms.
- FE `index.html` and service-worker hashes remain unchanged. Both R85 rollback
  archives passed checksum validation and final post-cleanup source manifests
  match canonical. R84 and R85 task staging was removed; rollback archives were
  retained.
- This adds one review and one implementation. Current totals are 1,981 in
  scope, 334 reviewed, 43 implemented, and 1,647 without a matched review
  receipt. Pleroma is 217 / 38 / 24 / 179 and remains highest yield at 24 of 38
  (63.2%); Fedify follows at 8 of 20 (40.0%).

## Pleroma #8045 CastAndValidate options in permissive mode, 2026-11-24

- Reviewed merge commit
  [`2f9252c8587ed758d89e8ec8f5c36381f50dd574`](https://git.pleroma.social/pleroma/commit/2f9252c8587ed758d89e8ec8f5c36381f50dd574).
  Its non-strict validation path omitted `cast_opts` on the first attempt, so
  `replace_params: false` only worked in strict mode or after an invalid request
  was retried.
- Canonical BE had the same gap. The first permissive cast now receives the
  caller's options. A focused regression test uses the existing favourites
  operation: the original string `limit` remains in `conn.params`, while the
  typed integer remains available in OpenAPI private cast data.
- Formatting and whitespace checks passed. The focused ExUnit command stopped
  before test execution because the locked `:gun` dependency's `erlang.mk`
  invokes `uname`, which this Windows environment cannot launch. Production
  `mix compile --warnings-as-errors` and the runtime check passed on both
  nodes. A read-only production-beam probe passed on both: with strict mode
  disabled in the probe process, the original string parameter remained in
  `conn.params` and the parsed integer remained in OpenAPI private data.
- Release `uf-upstream-20261124-pleroma8045-r86` deployed social-b at
  20:04:32 UTC, then social-a at 20:06:57 UTC, without a migration. Both live
  1,858-path manifests match canonical SHA-256
  `e26f4be5126fa2e68db5ff8a4ac5a2969f1e8e97145c914f888e5ff59a7839f1`.
  Both nodes remained active with zero restarts, ready with two connected
  peers, and passed direct API/profile/status HTML checks. The five-sample
  120-second soak passed. Compile/runtime warning and error matches were zero;
  the post-start warning journals had zero actionable lines. PostgreSQL stayed
  primary/streaming with an active `social_b` slot and about 3 ms replay lag.
  Rollback archives passed checksum validation and task staging was removed.
- No FE change applies; both FE artifact hashes remained unchanged. This adds
  one review and one implementation. Current totals are 1,981 in scope, 335
  reviewed, 44 implemented, and 1,646 without a matched review receipt.
  Pleroma is 217 / 39 / 25 / 178 and remains highest yield at 25 of 39
  (64.1%); Fedify follows at 8 of 20 (40.0%).

## Pleroma AVIF Accept quality, 2026-11-24

- Reviewed upstream commit
  [`359a963c0a35b1c91b67112875768ad5d3240d6b`](https://git.pleroma.social/pleroma/pleroma/commit/359a963c0a35b1c91b67112875768ad5d3240d6b).
  It makes AVIF preview negotiation honor an explicit positive `q` value and
  reject malformed, zero, out-of-range, or substring-only matches.
- Canonical BE already routes AVIF negotiation through the shared bounded
  `Pleroma.Web.MediaType.match/2` parser. It parses the media range, requires
  the exact allowed `image/avif` type, and accepts only quality values greater
  than zero and at most one. Existing matcher and media-proxy tests cover
  malformed/zero values and the JPEG fallback. No further BE or FE change is
  warranted.
- R86 canonical, social-a, and social-b source manifests pin the same current
  `media_proxy_controller.ex` and `media_type.ex` hashes, so this behavior is
  already present in the deployed source. No new build, test run, or rollout
  was needed for this no-change review.
- This adds one review and no implementation. Current totals are 1,981 in
  scope, 336 reviewed, 44 implemented, and 1,645 without a matched review
  receipt. Pleroma is 217 / 40 / 25 / 177 (62.5%); Fedify follows at 8 / 20
  (40.0%).

## Pleroma #7997 responsive image previews and AVIF, 2026-11-24

- Reviewed the three feature commits [`28cb5204d72b1b11c07d44578926b9168115eaf3`](https://git.pleroma.social/pleroma/pleroma/commit/28cb5204d72b1b11c07d44578926b9168115eaf3), [`227eeb631b53d0a5450f26e632b5b7aba34515c5`](https://git.pleroma.social/pleroma/pleroma/commit/227eeb631b53d0a5450f26e632b5b7aba34515c5), and [`3046dcad6de307da220882d486491f4de956a279`](https://git.pleroma.social/pleroma/pleroma/commit/3046dcad6de307da220882d486491f4de956a279), plus merge [`506fbf2a92cefba1d076066b84291bae8441dc65`](https://git.pleroma.social/pleroma/pleroma/commit/506fbf2a92cefba1d076066b84291bae8441dc65) for PR #7997. This adds four reviews. The fourth feature commit, `359a963c0a35b1c91b67112875768ad5d3240d6b`, was already reviewed and counted in the preceding receipt.
- The feature series adds allowlisted preview sizes, publishes smaller image variants with dimensions as `pleroma.image_sizes`, and optionally encodes those variants as AVIF. Canonical BE already bounds configured sizes to three values no greater than 1,600 pixels, accepts only exact configured size strings, and omits variants for unsupported media or invalid dimensions. Its attachment serializer and API schema expose the responsive preview list.
- Canonical FE validates the extension and builds `srcSet` only from HTTP URLs on the same origin and proxy path as the base preview. The gallery passes those candidates to the image element. The R81 artifact manifest contains the current entry and gallery chunks; direct social-a and social-b downloads match canonical FE `dist` SHA-256 values for `index-C9WX3ehg.js` and `media-gallery-CtNgV-HE.js`, and the live gallery bundle contains the `image_sizes` path.
- The native AVIF path uses the existing bounded FFmpeg/rav1e sandbox, limits encoding to preview sizes at most 960 pixels, and keeps the response dependent on `Accept` with `Vary: Accept`. This is already represented in canonical BE and preserves tighter per-node CPU and scratch limits than the upstream libvips setup. The FE and BE artifacts containing these paths are already served by both nodes; no source edit, new test run, or rollout was needed.
- Direct `/readyz` reads passed on both nodes with `ready: true` and two connected nodes. R86 canonical, social-a, and social-b source manifests contain identical current pins for the media proxy, status serializer, attachment schema, and transform helper.
- This adds four reviews and no implementation receipts. Current totals are 1,981 in scope, 340 reviewed, 44 implemented, and 1,641 without a matched review receipt. Pleroma is 217 / 44 / 25 / 173 (56.8%); Fedify follows at 8 / 20 (40.0%).

## Pleroma commit-level review reconciliation, 2026-11-24

The merge-level reviews for Pleroma PRs #8018, #7994, #8067 and #8072, along
with their native adaptation receipts, were already included in the preceding
counts. This reconciliation maps fourteen previously unmatched feature-branch
commits to those reviewed patch series and adds the separate branch-sync
merge below. The PR merge commits are not counted a second time.

| Commit | Review disposition |
| --- | --- |
| `07e3378f945112b5decc1fb42fd9658378cc7730` | #7994 exact Home selection. Native Home uses an exact `EXISTS` path for its bounded query; the full-query fallback currently runs with live `gin_fuzzy_search_limit=0`. |
| `810734db2e07cb91be337707ca8fe2d0d0662b14` | #7994 bounded window, cursor and filter behavior. Existing native 512-recipient gate, 8,192-row window, 250 ms cap, timeout/underfill fallback, and controller behavior are already deployed. |
| `cfa65677f25c6d5bda0b5d74fc93a31e6b0100dc` | #8067 validates discovered oEmbed endpoints. The native parser applies the existing HTTPS and host policy to discovery and page URLs. |
| `b8cd1a513fd01f5bbc425d25c6a211ebbb36aa10` | #8067 accepts declared JSON from oEmbed providers through the existing bounded fetch. |
| `055db60066872dd96c5f631c25799fabfca4eb0f` | #8067 uses the provider thumbnail. Native card selection already handles thumbnail data. |
| `3161913e6c5d7bb0b3a73d8d846c9375005b48f0` | #8067 adds YouTube oEmbed lookup. The native parser performs this only when enabled and sends a canonical video URL. |
| `c762bb86806454082c4ee90bed55e65afb469af4` | #8067 rejects non-string HTML and skips direct lookup when the parser is disabled. Existing native handling covers both constraints. |
| `9305e1c7b2c0ddfbe7158f165048a94f9dba4960` | #8072 filters plain ActivityPub `Link` attachments from media output. |
| `42fd6c38019370cd67ae44684e6193e98fa569f7` | #8072 regression test for hiding plain links while retaining typed media; the native StatusView suite covers this behavior. |
| `a4c62154dfd2e8453264d4efe8ff1914855497e5` | #8072 changelog-only commit; no runtime behavior. |
| `d123579cdf79ad466c9a63f00a1daebd71270761` | #8072 retains PeerTube and Funkwhale `Link` entries when they declare media. |
| `374e23adab7e587dba02144133f375a6a5049b8e` | #8072 changelog wording-only commit; no runtime behavior. |
| `01e99fb92929eefff1c0679c35b28850bd20953c` | #8072 also recognizes nested `mimeType`; the native filter accepts nested or top-level image/audio/video MIME types and requires a valid link URL. |
| `662cabbc0513fb99cd825702cd958f9fe54fb772` | #8018 animated WebP preview behavior; the native media helper preserves animation for ordinary previews and selects a frame only for explicit still previews. |
| `cb7381ae8a4cbf5b5fdfba32c24f8c827b100693` | Two-parent, non-first-parent merge titled “merge develop into media preview sizes,” with 873 changed paths. It synchronizes the feature branch with develop; #7997 already covers the feature behavior, so there is no additional native change. |

The #7994, #8018 and #8072 source pins were read directly from canonical BE
and both production nodes. HomeTimeline is
`ae8f28f1407e428e6916489a0f5040ee630471ac12302beae6f32fb4436cff96`;
StatusView is
`d248d1f9f82a39e03f8e6dc9480a3419220f5b3d5743258552f71bb9c7b2915f`;
MediaHelper is
`eb52ad993ffcabdf441f4d2a699a4127b6e9aeb8abcdc23a6b5536732e8c5d45`;
the media proxy controller is
`8a3f50dd0034f23ba3c91837a362878c05b8809f412200b19b59c4430e2d0f48`. Both
nodes returned ready with two connected peers. The #8067 parser modules were
also covered by the earlier two-node release receipt. No new BE or FE source
change, test run or deployment was needed in this reconciliation.

These 15 distinct feature-branch SHAs are mapped to patch reviews and
adaptation receipts that were already recorded at the PR level. This is
retrospective commit-level accounting, not fifteen fresh patch reviews and
not new implementation receipts. The cumulative matrix counts each SHA once.

## Mastodon 42-commit review and frontend rollout, 2026-11-24

- Reviewed all 42 commits from `fe9d1508663a3394ef28ad60afe80cc7fb04ac71` through `2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f`. The commit-by-commit dispositions are in the detailed audit document. One behavior was missing locally: direct statuses could appear in account/profile timelines. The canonical FE now filters `visibility=direct` from Home and account timelines, including streamed updates, while keeping Messages available.
- FE source and focused regression coverage are in `src/selectors/index.ts`, `src/selectors/status-hydration.test.ts`, and `CHANGELOG.md`. The focused Vitest run passed 20 tests; targeted ESLint, `yarn check`, immutable install, and production build passed. No Mastodon change required a BE runtime-code adaptation. The Terser patch also applies to the FE build chain, which currently resolves 5.51.2 transitively; the upstream 5.51.4 was published on 2026-11-20 and is still inside this repository's `npmMinimalAgeGate: 1w`, so that package update is deferred until eligible.
- Release `uf-upstream-20261124-mastodon41884-r87` deployed the same 1,987-file build on social-b first, then social-a. Each overlay installed 1,065 manifest paths (801 additions and 264 replacements). The two rollback archives were retained. Both nodes now serve the same static index SHA-256 `3d8e5bd0f877923d0a5077a545effa4b129c0b031c411121e464d6ecd3938f34`, entry bundle SHA-256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153`, and service worker SHA-256 `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`. The instance-owned `report.html` and local changelog backup were preserved.
- Direct readiness and artifact verification passed on both nodes with two connected nodes. Public root and deep routes returned HTML referencing the new entry; public JavaScript and service-worker downloads matched the artifact hashes. Recent journals had planned-drain `/readyz` 503s only (301 on A, 756 on B); no other 5xx, HTTP 500, static-file misses, or controller errors were found.
- The in-scope corpus excludes 877 Discourse non-ActivityPub commits and retains its three ActivityPub commits. Pleroma brought back the most useful changes by volume and review yield (25 implementations from 59 reviews, 42.4%); Fedify followed with 8 from 23 (34.8%). Gancio contributed 6; Mbin 3 from 14 reviews (21.4%).

## Fedify backfill loader origin checks, 2026-11-24

- Reviewed [108da38fd31016dbda9062f7581eb02b98d049b4](https://github.com/fedify-dev/fedify/commit/108da38fd31016dbda9062f7581eb02b98d049b4), [7f16f08aab776b3af424981837bb9902e6ce7a17](https://github.com/fedify-dev/fedify/commit/7f16f08aab776b3af424981837bb9902e6ce7a17), and [b538083e234b434281893ede0f3c2ece2400322e](https://github.com/fedify-dev/fedify/commit/b538083e234b434281893ede0f3c2ece2400322e). The first adds documentation and regression cases for loader results claiming another origin. The second closes an opaque-origin comparison gap and preserves synchronous loader support. The third extends tests to embedded items, Create activities, pages, reply relations, and shared caches.
- The BE has a different boundary. `ActorOutboxBackfillWorker` accepts same-origin outbox and item identifiers, extracts identifiers instead of ingesting inline objects, then schedules ordinary remote fetches. `Pleroma.Object.Fetcher` checks the requested identifier and final response origin before returning data. Existing fetcher tests cover spoofed responses, redirect impersonation, and canonical identifiers. The opaque-origin and embedded-loader cases do not expose a missing BE or FE behavior, so no source adaptation or rollout was needed.
- The official Mastodon `main` and Pleroma `develop` heads still match the recorded audit SHAs (`2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f` and `8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6`). No new Mastodon or Pleroma commit was reopened.
- This adds three fresh Fedify reviews and no implementations. Current totals are 2,023 in scope, 400 reviewed, 45 implemented, and 1,623 without matched review dispositions. Fedify is 499 / 23 / 8 / 476 (34.8%).

Historical cumulative matrix checkpoint, 2026-11-24 (total / reviewed / implemented / remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 23 | 8 | 476 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 59 | 25 | 158 |
| **Total in scope** | **2,023** | **400** | **45** | **1,623** |

## Fedify WebFinger deadline warning and R88 rollout, 2026-11-25

- Four fresh Fedify commits covered a whole-request deadline, timeout diagnostics, cumulative actor-handle alias bounds, and active cancellation tests. The first three behaviors are already covered by the local 10-second WebFinger deadline and owned-worker cleanup, except for the warning: the worker is killed before its inner debug log. Canonical BE now emits a generic timeout warning with configured `timeout_ms` only; the existing deadline test asserts it. No FE change applies.
- Formatting passed. The focused ExUnit test could not run on Windows because `erlang.mk` invoked Unix `uname` while rebuilding vendored Gun. Production compilation with warnings as errors and the staged runtime selector check passed on both nodes.
- R88 deployed social-b first, then social-a. Both nodes are active with zero restarts, matching canonical hashes for the three changed files, two connected peers, healthy readiness checks, and empty warning-level journals since startup. Public health is alive. No migration was run. The scoped rollback archives remain under `/var/backups/unfathomably/uf-upstream-20261125-fedify-webfinger-r88/`.
- The 877 Discourse core non-ActivityPub commits remain excluded. Its three ActivityPub commits were already reviewed and were not reopened.
- The Pleroma reconciliation above is mapped from PR patches that were previously reviewed; it adds commit-SHA dispositions, not 15 fresh patch reviews.

Cumulative matrix checkpoint before the Fedify portable-verifier reviews, 2026-11-25 (total / reviewed / implemented / remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 30 | 9 | 469 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 59 | 25 | 158 |
| **Total in scope** | **2,023** | **407** | **46** | **1,616** |

## Fedify portable verifier and sponsor metadata, 2026-11-25

- Reviewed [88cf3af2120d8bd43d38ff95f3b7d438e43c4822](https://github.com/fedify-dev/fedify/commit/88cf3af2120d8bd43d38ff95f3b7d438e43c4822), [ac050b058f70729c1eb350c7817ad14f30c02766](https://github.com/fedify-dev/fedify/commit/ac050b058f70729c1eb350c7817ad14f30c02766), and [119852c8163e58656f36f5c65948d9f2d8b7598e](https://github.com/fedify-dev/fedify/commit/119852c8163e58656f36f5c65948d9f2d8b7598e). The first updates sponsor lists. The second adds a Fedify-specific lint rule for vocabulary-object `clone()` calls that lose a portable-object verifier before dereferencing. The third adds verifier handling and a warning to Fedify's generated vocabulary cloning path.
- These verifier changes apply to Fedify vocabulary classes and FEP-ef61 portable-object dereferencing. The BE source has no `ap://` portable-object path or Fedify vocabulary `clone()` API. FE `.clone()` calls are Fetch `Request` or `Response` clones and do not carry ActivityPub vocabulary verifier state. No BE or FE behavior is missing to adapt.
- Mastodon `main` remains `2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f`; official Pleroma Forgejo `develop` remains `8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6`; Fedify `main` remains `14c2c26aac3ff55e2c861221dd9cab5650215478`. No new Mastodon or Pleroma commits were found since the previous source check. The GitHub Pleroma mirror is stale, so use the official Forgejo branch.
- This adds three fresh Fedify reviews and no implementations. No code changed in this review batch, so no source tests or build were run.

Pleroma remains the leading source by implementation count and review yield:
25 / 59 (42.4%). Fedify follows at 9 / 30 (30.0%).

## Fedify backfill origin security fix, 2026-11-25

- Freshly reviewed [3678d3d21a624393fc33a55a954ee1303c702203](https://github.com/fedify-dev/fedify/commit/3678d3d21a624393fc33a55a954ee1303c702203), associated with [GHSA-x58x-xx7h-7rh4](https://github.com/fedify-dev/fedify/security/advisories/GHSA-x58x-xx7h-7rh4). Fedify stopped trusting cross-origin embedded objects during backfill, switched vocabulary accessors to origin checking, and rejected custom loader results whose declared ID origin differed from the requested IRI. The upstream docs also state that backfilled data remains unverified and must be authenticated before trust or persistence.
- The canonical BE backfill worker filters outbox and page URLs and selected item identifiers to the actor origin, extracts IDs rather than ingesting inline bodies, and enqueues ordinary remote-fetch jobs. `Pleroma.Object.Fetcher` applies containment against the requested ID and its tests reject mismatched actor origins. These local boundaries cover the applicable trust rule; no BE or FE change applies.
- This is one fresh SHA review in the same security area as the already-recorded Fedify loader-origin follow-ups. The earlier SHAs were not reopened. No source code changed, so no tests, build, or deployment were run.

Current cumulative matrix (total / reviewed / implemented / remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 59 | 25 | 158 |
| **Total in scope** | **2,023** | **408** | **46** | **1,615** |

Pleroma remains the leading source by implementation count and review yield:
25 / 59 (42.4%). Fedify has 9 / 31 (29.0%).

## Pleroma idempotency and admin-delete contracts, 2026-11-25

- Freshly reviewed PR #8066 (`fix/idempotency-in-flight`) and PR #7999 (unknown nickname during admin deletion). Six unique in-scope SHA dispositions were added: #8066 branch commits `150c92ad2822a43df8ba401aab6a517bb9ff672c` and `b28b1071990c54377a3c2aa1f7485e97c64fd477`, plus merge `12af7e6501f0a1e357207b24870b8a042bb9eac7`; #7999 commits `ae847527524fbb93e0c19f7dea63a2b3872d17ed` and `9ad5229e6b0d119133e92642d1df5032dae15f10`, plus merge `a63a2c90eba4221a52bd36033152b0243219ac84`. These SHAs and PR numbers had no earlier review receipts. PRs #8069 and #8071 were found in prior receipts and were not reopened.
- #8066 reserves an idempotency key during request processing to prevent concurrent duplicate operations. Canonical BE already uses a cluster-wide `:global` lock for the scoped key through response completion, then replays a cached response; its tests cover concurrent same-key requests. No behavior change applies.
- #7999 rejects a destructive batch with 404 if any nickname no longer resolves. Canonical BE already checks for `nil` before role checks or deletion. Added the missing 404 response to the delete-users OpenAPI operation and a regression case proving that a valid account in a mixed known/unknown request remains active and produces no moderation log. This adds contract and test coverage without changing runtime controller behavior.
- Formatting and `git diff --check` passed. Focused ExUnit did not execute: the Windows run failed while vendored Gun's `erlang.mk` invoked Unix `uname`. The canonical BE has the API-schema and test changes; no FE change applies.
- No rollout occurred. The pre-change canonical `user_controller_test.exs` hash was `850a7fe4ccb7333918132c69a9840300b91ed94315e4a1abd8a59366ede2df3c`, while both live nodes had `22192be1c8029e1e1f6e2fd983cbfbfa2b7105e18f5c334077072e4b3be5a95f`. That pre-existing source-tree difference requires a full manifest reconciliation before staging; social-a and social-b were not modified. The existing R88 BE release remains active.
- Latest matrix: 2,023 total / 414 reviewed / 47 implemented / 1,609 remaining. Pleroma is 217 / 65 / 26 / 152; its review yield is 40.0%. Fedify follows at 9 / 31 implementations/reviews (29.0%). The three Discourse ActivityPub commits remain complete; all 877 Discourse non-ActivityPub commits remain excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 65 | 26 | 152 |
| **Total in scope** | **2,023** | **414** | **47** | **1,609** |

## Pleroma #7999 deployment R89, 2026-11-25

- Follow-up to the two fresh PR reviews above: #8066 remains fully covered by the existing cluster-wide idempotency lock and has no source change. PR #7999's runtime 404 guard already existed, so the adaptation adds the missing `404 ApiError` response to the admin delete-users OpenAPI operation and a regression test for an unknown nickname in a mixed request. The test file remains test-only and was not overlaid in production.
- The canonical operation also contains the existing nullable-email response schema adjustment. It was reviewed as part of the exact file delta and preserved. The changelog now records both admin response-contract corrections. The nginx-template delta is two comments in a fully commented-out block and has no active configuration effect.
- Release `uf-upstream-20261125-pleroma-admin-delete-contract-r89` rolled social-b first, then social-a, with no migration. The three deployed files match canonical on both nodes: `CHANGELOG.md` `dc19d6322fd9f9e37cd1b0491037b43a3ab2ff40e57fab2bc96bd810ad0f7971`; `installation/pleroma.nginx` `2dd90d8047743a848bfaf67ec052466efdab555e3c3ad7a3120ebcbd61006570`; `lib/pleroma/web/api_spec/operations/admin/user_operation.ex` `1ae66fedb611db214c5c1b728e698e233a729b465fa051b7237281ecff1703cd`.
- Both nodes passed `MIX_ENV=prod mix compile --warnings-as-errors` and the runtime HTML-selector probe. Direct readiness is HTTP 200 on social-a and social-b, each reporting two connected nodes and healthy database, replicated media, drain, and cache checks. Both services have zero restarts and empty warning-level journals since restart. Public `/healthz`, `/`, `/api/v1/instance`, a local profile and a public status returned the expected responses; the root JS asset `/packs/index-CXLRR-ut.js` returned HTTP 200 on both nodes. PostgreSQL remains streaming (`18/main`, async) with slot `social_b` active.
- Scoped preimage archives passed checksum verification: social-b `71fe7bce047710b05e4b4a23524fb75dee0770d31d63aa34946c49122d1c1721`; social-a `4b808a5e9f5661ccfcd027ff8f7f20a4e8fe8e0ed0e1b6868f92408c862366f7`. The focused ExUnit case did not run: the Windows/Cygwin toolchain failed linking `argon2_elixir`, so no test assertion ran. The source/test-tree parity differences remain outside this runtime overlay.
- No FE code change applies to these Pleroma patches. The existing frontend root and JS entry served successfully from both nodes. This rollout does not change the commit matrix counts: 2,023 total / 414 reviewed / 47 implemented / 1,609 remaining.

## Pleroma #8030 peer-list review and rollout R90, 2026-11-25

- Freshly reviewed [Pleroma PR #8030](https://git.pleroma.social/pleroma/pleroma/pulls/8030): branch commits `8e3404a239415e95be53f8f38e4e3f331ca56789`, `db11e5e790eb255742155a806652e2732cf841ca`, `e8f238359f6a35a34094dfd5f02a653048c22c6e`, `958166589ef5a77f0274e2f5b5cb76273ed940ac`, and `1849356abe698cee3c9590944d3883e1758aafc1`, plus merge `160c5c8f7d791db53781c9733aafb2867cb02e4b`. This adds one fresh patch review and six unique SHA dispositions; none had a prior receipt.
- The PR adds actor hosts to `instances`, backfills existing actors, tracks new and refreshed remote actors, excludes the local host, and refreshes peers every five minutes. Canonical BE already avoids repeated full scans with a recursive walk over the indexed nickname-host expression and refreshes cached stats hourly. The `instances` table also records hosts from object fetches, reachability, and RSS discovery, so it is not an actor-only peer index here. The migration, table-backed query, shorter interval, and split-domain AP-ID semantics were not adopted.
- One gap did apply: locally hosted protocol mirrors can be remote accounts with this server's host in their nickname. `Pleroma.Stats.remote_peer_hosts/0` now normalizes `Pleroma.Web.Endpoint.host/0` and filters it from peers before `domain_count` is calculated. This adapts commit `958166589ef5a77f0274e2f5b5cb76273ed940ac`. A focused stats regression case and changelog entry were added. No FE source change applies.
- `mix format --check-formatted` and `git diff --check` passed. The focused ExUnit attempt stopped before assertions because Windows `mix.ps1` could not provide `uname` to vendored Gun's `erlang.mk`; no test database connection occurred.
- Release `uf-upstream-20261125-pleroma-peer-self-filter-r90` rolled social-b first, then social-a, without a migration. Both nodes passed `MIX_ENV=prod mix compile --warnings-as-errors` and `build_scripts/unfathomably-runtime-check.exs`. Their 1,858-entry deployable-source manifests match canonical. Direct readiness reports two peers, healthy database, replicated media, and no drain; restart counts are zero and warning journals are empty since each R90 start.
- On both nodes, `/api/v1/instance/peers` returned 30,134 hosts, equal to `domain_count`, with `social.fbxl.net` absent. `/`, `/api/v1/instance`, a local profile route, and a public status route returned 200; profile HTML retained the ActivityPub alternate link. The live FE entry `/packs/index-CXLRR-ut.js` returned SHA256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153` on both nodes. Public health is alive. PostgreSQL is streaming async with the `social_b` slot active and a streaming standby receiver.
- Deployed `lib/pleroma/stats.ex` SHA256 is `7cb9e4134120bf6d61b769acb1fd161ed1904147817b207b97d4a21079ce946f`; `CHANGELOG.md` is `fe712f76ea1b78505a8356df005856272a71b99a44a07124f0c989f4b69595c7`. The regression test remains canonical-only at `c47cd1c95675af69cc344bfd224948aa2c1c07c15f5d8404eab3a515bc43eac8`. Verified retained rollback archives: social-b `94b19ee7aedfd754e97a42e7517bff9a1f1fcd6e85db9f42a8b893d9fb239ebf`; social-a `05c63652d194790a79e1a6d1a5824f8b71b19281f13415b593c463205fd6c693`. R90 staging and uploaded helpers were removed.
- Matrix now records 2,023 total / 420 reviewed / 48 implemented / 1,603 remaining. Pleroma is 217 / 71 / 27 / 146, with a 38.0% adaptation yield; Fedify follows at 9 of 31 (29.0%). The three Discourse ActivityPub commits remain complete, while the 877 non-ActivityPub Discourse commits remain excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 71 | 27 | 146 |
| **Total in scope** | **2,023** | **420** | **48** | **1,603** |

## Pleroma #8028 review and deployment R91, 2026-11-25

This batch contains one fresh PR patch review and 11 unique SHA dispositions. The merge SHA is recorded for matrix coverage, not counted as another patch review. No earlier commit was reopened.

| SHA | Disposition |
| --- | --- |
| `addbf235461c4a0edbb4e82a8e68230f5de2559f` | Adapted GPS filtering for supported image formats. |
| `51800008ebdcb026d38a9b9ceb1bcbc7788f4942` | Added the ExifStripper dependency. |
| `55bf6b851d702979d40fa74a2356ae59e10faabc` | Adapted the 0.1.3 dependency update. |
| `d1deb9da4546ef27c426c0cd98e9dad6adbaaa7f` | Intermediate 0.1.2 update; superseded by 0.1.3. |
| `e083a299c340096299184c71ec3056437690cd9c` | TIFF/XMP documentation; no separate behavior to adapt. |
| `ce8b2276c290240205a074fdc0771e8bf4b3db92` | ConfigDB migration no-op safety; no matching config migration here. |
| `bd6602f4ce939b5f7d3817cc276e10f73812467e` | ConfigDB migration; not applicable to this source. |
| `114d683683837c25cd0fbd2c789378583ff65478` | Removing ExifTool documentation; not applicable because ExifTool remains for other formats and descriptions. |
| `df280b1d6b1bb76777b6f4092ca4e5fc373e25fa` | Instance generator change; not applicable. |
| `dd337b92f1b561c86b79f7491b08e068a3ac3a6f` | Legacy filter alias compatibility; existing filter name is retained. |
| `3e9dc477c98f078989f3455242c1380f763aa554` | Merge commit; no unique patch payload. |

The adaptation adds ExifStripper 0.1.3 and routes WebP, HEIC/HEIF, and AVIF uploads through its bounded Elixir parser. Other image formats continue through ExifTool, SVG remains unchanged, and unsupported or unreadable input fails closed. The dependency resolver also updated Finch to 0.25.0 and Telemetry to 1.4.3; the production lock hash stayed identical on both nodes after dependency resolution. WebP and HEIC fixtures with GPS metadata passed the standalone Elixir/ExifTool harness, including a second-pass no-op check. The focused ExUnit suite did not run on Windows because the local Argon2 NIF link failed before assertions.

The first B restart exposed an earlier R90 startup-order bug: `Pleroma.Stats` read `Pleroma.Web.Endpoint.host/0` before Phoenix initialized endpoint runtime state. The canonical code now reads the configured endpoint host from application configuration, with `localhost` as the test/default fallback. This is a correction to the existing R90 adaptation, not another upstream review. A production config probe reported `social.fbxl.net` on both nodes.

Release `uf-upstream-20261125-pleroma-gps-stripper-r91-startup-fix` deployed social-b first, then social-a, with no migration. Both nodes passed production dependency resolution, `MIX_ENV=prod mix compile --warnings-as-errors`, and the runtime HTML-selector check. The final five runtime hashes match canonical on each node: `mix.exs` `e46545bc87bd53e1cb4625c055e999828ebd832875432c7693f79c585e360cf1`; `mix.lock` `fc15ed32a26e114c54a091c4fe6f2758a2fd4eb88293fdd39b2f88b4e611c060`; `lib/pleroma/upload/filter/exiftool/strip_location.ex` `b40b8cd61408e4cd8589f1c8fd871099ea617531bd651e702214707ee5929b87`; `lib/pleroma/stats.ex` `ac5629fa18b5ebdbe838239c5f4859e8840c9546e744241349fe8b949e9d30f2`; and `CHANGELOG.md` `ae0520a2e09e485b1af484b33ccb3e93f84bed9305b209867c8d957f0b9571fc`.

Final direct readiness on both nodes reports the correct node ID, two connected nodes, healthy DB/cache/drain checks, and replicated media. Both services are active with zero systemd restarts and no error-level journal entries after the corrected start. The upload filter config probe confirms `Exiftool.StripLocation` is enabled on both. Direct `/`, `/api/v1/instance`, a local profile, and a public status return 200 on each node. Both roots reference `/packs/index-CXLRR-ut.js`, which returns HTTP 200 with SHA-256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153`. Public `/`, `/api/v1/instance`, and `/healthz` also pass. PostgreSQL remains async streaming to social-b with the `social_b` slot active.

The canonical FE had no applicable source change. The existing frontend entry was verified directly on both nodes. Scoped rollback archives are retained: B's initial R91 preimage `236de0fa134a42801026791bebd8a89ecfc83f32f476539d956791f3e9dc1950`, B's pre-startup-fix state `09bb49fa4d60cfffa606975617bfbd0337f1dce5a197c54358dc1c19709000e6`, and A's preimage `a69a3a78bac4ca3928fa4bc5a907250100a1adbead039d386e81fb1df19a3e89`.

## R92 Pleroma #8054 review and Mastodon receipt correction, 2026-11-25

Pleroma PR #8054 had already been assessed in the earlier inventory and was reopened unnecessarily in R92. Its branch SHAs 580e2363bd194fb589cd3fb86dbe0532459acab1 and a45278646ad79348738c912bbb96d85df9003c47, plus merge SHA a32fcee3f9b31567d9858a2b669f6ca6bc421c83, are mapped to that prior review. Canonical BE already has stricter SMTP TLS trust and relay identity handling, and gen_smtp 1.3 is already required and locked. Existing tests cover implicit TLS, STARTTLS, CA and hostname rejection, IP relays, overrides, and plaintext cases. R92 added no fresh patch review, source edit, test run, or deployment for #8054.

The 77 Mastodon SHAs between saved TSV head 9bd703117f9945f9a3ac657ba045e2549898bfcc and current main head 2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f were already dispositioned in the prior 30-commit interval, five-commit extension, and 42-commit review. I redundantly fetched and reread 2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f after consulting only the TSV; it remains one prior review. The Discourse ActivityPub set remains 3/3 and was not reopened. Pleroma #7994 was skipped after its existing PR and branch-commit receipts were found.

Canonical and live hashes match on social-a and social-b: mailer.ex e495702c4301e92e1e9d33ea670f918ad69b6996eb356c56422407ecf195f1d9, mix.exs e46545bc87bd53e1cb4625c055e999828ebd832875432c7693f79c585e360cf1, and mix.lock fc15ed32a26e114c54a091c4fe6f2758a2fd4eb88293fdd39b2f88b4e611c060. No FE change applies.

R92 added three SHA mappings to the prior #8054 review, with zero fresh patch reviews and zero implementations. The in-scope matrix remains 2,023 total / 434 reviewed / 51 implemented / 1,589 remaining. Pleroma is 217 / 85 / 30 / 132. The three Discourse ActivityPub commits remain closed at 3/3; all 877 non-ActivityPub Discourse commits remain excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 85 | 30 | 132 |
| **Total in scope** | **2,023** | **434** | **51** | **1,589** |

## R93 Pleroma SHA reconciliation, 503 cooldown deployment and review correction, 2026-11-25

No patch was freshly reviewed. The four #8004 commit SHAs (d13000b2b9768449e9d0c09633e8b1d193b64018, 2c872cf4741a026562be9e5506adc63f8377c1c9, 0667705b773162f86ae4ddc6ceef200219e1d984, b5726f673626ee9bbe3c63d658e0de5230032346) and four #8049 SHAs (4070b7be21a28fa2f994483a5111922a9b363f73, b29d9d09810c58a1e48c85796d75283b74eb0ffb, 8ce283f966376409ec92160962f14ccf85018b8b, b1c51018a32240297c26f905e8483070b8419ec2) were mapped to prior PR reviews. These eight mappings increase commit-level coverage; they are not fresh patch reviews.

Four redundant rereads were identified: Mastodon SHA 2c32e5016937aa1b2b5b5c2b3d210669e1bfb47f and Pleroma PRs #8054, #8049 and #8004. The three Discourse ActivityPub commits were not reread. #7994 was skipped before patch fetch after its existing receipt was found. All 877 non-ActivityPub Discourse commits remain excluded.

Implementation: extend the existing per-origin cooldown from HTTP 429 to HTTP 503, preserve the response status, cap waits at one hour and use numeric X-RateLimit-Reset when Retry-After is absent. Canonical BE changed in CHANGELOG.md and the two remote cooldown modules; FE had no applicable source change. The update ran on social-b first, then social-a. Both nodes passed production compile with warnings as errors, the runtime HTML selector check, direct readiness, and full 1,858-path source parity. There were no migrations and no new journal warning entries. The three-file rollback archives remain on both nodes through the soak.

The public timeline route requires authorization and no trending statuses were available, so no status/profile pair was used for an additional anonymous HTML read. Root HTML and /api/v1/instance returned 200 on both nodes. No social data was written.

R93 adds eight SHA dispositions and one implementation with zero fresh patch reviews. The matrix is 2,023 total / 442 reviewed / 52 implemented / 1,581 remaining; Pleroma is 217 / 93 / 31 / 124.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 93 | 31 | 124 |
| **Total in scope** | **2,023** | **442** | **52** | **1,581** |

## R94 Pleroma #8052 IPv6-only host support and HA rollout, 2026-11-25

One fresh patch review covered [Pleroma #8052](https://git.pleroma.social/pleroma/pleroma/pulls/8052). Its branch SHA `6f31149d21b2e7e39ff48df3dd8e28602fc3ac53` adds IPv6 fallback for Gun connections to IPv6-only hostnames. Merge SHA `ec6c522ba6324c07a2e2b4c1c8b2851bff5a00b4` is recorded as a SHA disposition and carries no distinct implementation. No previously reviewed patch was reopened; the three Discourse ActivityPub commits remain closed and the 877 non-ActivityPub commits remain excluded.

The canonical BE retries a direct hostname connection once with `:inet6` after the exact Gun `:nxdomain` failure. It preserves caller TCP options, respects an explicitly selected address family, and does not retry IP literals. Gun supervision is enabled by default so a failed connection can be closed before the retry. The adaptation is in `CHANGELOG.md`, `lib/pleroma/gun/conn.ex`, and `lib/pleroma/gun/connection_pool.ex`. No FE source change applies.

The production preflight exposed a helper bug: Proxmox cluster status identifies nodes with `name`, not `node`. The first preflight stopped at that read-only assertion; a separate attempt to run it inside the application container stopped at the first `pvesh` command. Neither attempt changed source or services. A corrected, separately pinned R94b package passed the full preflight before rollout.

Release `uf-upstream-20261125-pleroma-ipv6-only-r94b` deployed social-b first at `2026-11-25T10:30:46Z`, then social-a at `2026-11-25T10:33:53Z`. Both nodes passed `MIX_ENV=prod mix compile --warnings-as-errors` and the runtime check. No migration or social-data write occurred. The 1,858-path canonical source manifest matches both nodes at SHA-256 `8f3229e3f06fc4661c5bd6c8ccb64d4958c4380c60e266ac6ceddb0dca6246e9`. Both direct `/readyz` responses report DB, replicated media, drain and cache healthy, with two connected nodes. The services have zero restarts; their post-start warning captures contain only `-- No entries --`. Public health, direct and public root HTML, and `/api/v1/instance` return 200. The existing FE JS entry has the same SHA-256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153` on A, B and the public route. PostgreSQL remains in async streaming replication with the `social_b` slot active.

Rollback archives are retained: social-b `d1bae89e8606ede178f2e7b657877334949b693886f1f5fa55dd9fa7022d9527`, social-a `35407eac09e00ff061c739359916bfed63f03646ed15dcef16e3111d5ed0eb6b`. The source format and diff checks passed locally. ExUnit was not run.

R94 adds two reviewed commit-SHA dispositions, one fresh patch review and one implementation. The matrix is 2,023 total / 444 reviewed / 53 implemented / 1,579 remaining; Pleroma is 217 / 95 / 32 / 122.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 95 | 32 | 122 |
| **Total in scope** | **2,023** | **444** | **53** | **1,579** |

## R95 Pleroma #8055 security dependency reconciliation, 2026-11-25

One fresh patch review covered [Pleroma #8055](https://git.pleroma.social/pleroma/pleroma/pulls/8055). Branch SHA `9b7c59bc216749a1546fcc12524331af20e07bab` and merge SHA `f71474b10bd9d9be525932a66b0a88432195c4b4` update `ssl_verify_fun` and `phoenix_html` for [CVE-2026-117666](https://cna.erlef.org/cves/CVE-2026-117666.html) and [CVE-2026-117645](https://cna.erlef.org/cves/CVE-2026-117645.html).

No code or dependency change was needed. The canonical lock already uses `ssl_verify_fun` 1.1.9 and `phoenix_html` 4.4.0. Both are fixed releases; 4.4.0 avoids downgrading to the patch's 3.3.5. The production source manifest already matches this lock on both nodes. No deployment or test run was needed.

R95 adds two reviewed SHA dispositions and one fresh patch review, with zero implementations. The matrix is 2,023 total / 446 reviewed / 53 implemented / 1,577 remaining; Pleroma is 217 / 97 / 32 / 120.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 97 | 32 | 120 |
| **Total in scope** | **2,023** | **446** | **53** | **1,577** |

## R96 Pleroma #8047 context and API validation, 2026-11-25

One fresh patch review covered [Pleroma #8047](https://git.pleroma.social/pleroma/pleroma/pulls/8047). The five branch commits are `b486a84fef3090e70eadb215f62a8474edcde1d6`, `c3fb297b895e8ea02a6f54f041e2a6b6858485de`, `58a6534a44f2cfc7214b915f2919374f70158fbf`, `88a9562a9b09bf7612b9e0c29eacf025e80a5a3e`, and `d601a94c693161bb8c371f4187a8f4a96f093bb5`. Merge SHA `23f9484a76a717c11b9f18f78be55090e35c4865` is a sixth SHA disposition with no unique patch behavior. No prior #8047 review receipt was found.

Two changes apply to this backend. The context query now adds the local-public recipient only for a local viewer, so local-only replies appear in local users' thread contexts while remote and anonymous queries keep their prior recipient sets. Permissive API validation now repeats query cleanup when a pass changes the query map, stopping after 20 retries and returning the current validation error if cleanup stops making progress.

The Question fix is already present: `QuestionValidator.fix/1` runs the shared `ArticleNotePageValidator.fix/1`. The media-preview implementation already keeps its follow-up redirect on the local signed preview route and serves generated previews there; the reviewed upstream main-host redirect failure is absent. For removed ConfigDB modules, this checkout's string converter does not load those modules, and per-setting transfer errors are rescued; no matching failure path was identified. These three changes need no source patch. No frontend change applies.

The source adaptations are in `lib/pleroma/web/activity_pub/activity_pub.ex`, `lib/pleroma/web/api_spec/cast_and_validate.ex`, and `CHANGELOG.md`. The source format check and `git diff --check` passed. ExUnit tests were not run.

The first R96b package was rejected locally because its baseline hash pins were wrong and was never uploaded. The corrected-pin R96b package then failed the full manifest comparison on social-b because Windows line endings changed the generated candidate manifest; its deployment trap restored and verified social-b, and social-a was untouched. The rebuilt R96c package normalized the manifest to LF, passed read-only preflight on both nodes, and matched the 1,858-path candidate manifest at SHA-256 `eeda18bd9282ec8b1fd6859963fc1c49544cb0f6dda4b91de09fa65e096fec34`.

R96c deployed social-b first at `2026-11-25T11:32:01Z`, then social-a at `2026-11-25T11:34:30Z`. Both passed `MIX_ENV=prod mix compile --warnings-as-errors` and the runtime HTML-selector check. The compile logs have no warning/error matches; the post-start warning captures contain only `-- No entries --`. Both `/readyz` endpoints report ready with two connected nodes and healthy database, replicated media, drain, and cache checks. Direct node `/healthz`, public `/healthz`, `/`, and `/api/v1/instance` returned HTTP 200. No migration or social-data write occurred. PostgreSQL preflight showed the primary on A with asynchronous streaming to the active `social_b` slot.

The rollback archive SHA-256 is `58e4fac8124241c02883258edea77b66b5ebbc299f887a52c36a2212a99b6a72` on both nodes. No FE source patch applies; the live JS entry `/packs/index-CXLRR-ut.js` has the same SHA-256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153` on A, B, and the public route.

R96 adds six reviewed SHA dispositions, one fresh patch review, and two implementations. The matrix is 2,023 total / 452 reviewed / 55 implemented / 1,571 remaining; Pleroma is 217 / 103 / 34 / 114.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 103 | 34 | 114 |
| **Total in scope** | **2,023** | **452** | **55** | **1,571** |

## R97 Pleroma #8050 ActivityPub and Mastodon interop, 2026-11-25

One fresh patch review covered [Pleroma #8050](https://git.pleroma.social/pleroma/pleroma/pulls/8050). Its four branch commits are `542f8b2aef34a1a3cade2d7e3e52ef0c80e3889c`, `13663cba71d4e643b6c080caabc8e590c19001e0`, `e0546f188da23c9babb4589c2fc7286d4699cc0f`, and `654a41b2c92acf7fe462c5452fc36d408e32b494`. Merge SHA `4b08f7a5534b35fcdce816326e1b4da74374028c` is the fifth disposition and adds no unique patch behavior. No prior PR or SHA review receipt was found.

The data-URL proxy change is already covered: `url_proxiable?/1` accepts only valid HTTP(S) URLs. Three changes were adapted. Marker `updated_at` now uses the existing Mastodon UTC date formatter. A signed Follow delivered to a personal inbox may omit that account from `to` only when its object still identifies the inbox recipient; all other recipient checks remain. Emoji reaction validation now wraps a single JSON-LD tag object before casting the embedded list.

The canonical BE changes are in `CHANGELOG.md`, `lib/pleroma/web/mastodon_api/views/marker_view.ex`, `lib/pleroma/web/activity_pub/utils.ex`, and `lib/pleroma/web/activity_pub/object_validators/emoji_react_validator.ex`. Format and whitespace checks passed. No ExUnit tests were run, and no FE source change applies.

The initial local packaging draft omitted the emoji validator from one rollback archive command; that was caught before upload. Corrected R97d passed shell syntax and every release pin check. Its 1,858-path candidate manifest SHA-256 is `07a0a63907c385e2cfd524a40f3079607f02ce238a8b82c3328e4b46a5b2b1ec`; only the four listed paths differ from the R96c baseline. The overlay SHA-256 is `1d4e1c96ba66f23465474b997480b289d7e7b4885e369ea3be5f1785a30f12dd`, and the staged archive SHA-256 is `68740c7e76ecdf297eb88a5de9aa7ca14afbc5d67def74ce95382abd0e29561e`.

R97 deployed social-b first at `2026-11-25T12:31:33Z`, then social-a at `2026-11-25T12:34:16Z`. Both passed `MIX_ENV=prod mix compile --warnings-as-errors`, the runtime HTML-selector check, and exact 1,858-path manifest comparison against the candidate. Both are active with zero restarts and ready with two connected nodes; database, replicated media, drain, and cache checks are healthy. Compile logs have no warning/error matches and the post-start warning captures contain only `-- No entries --`. Direct and public `/`, `/api/v1/instance`, and `/healthz` returned HTTP 200. Five readiness/public-health samples over two minutes passed. No migration or social-data write occurred.

The retained rollback archive SHA-256 is social-a `b2a3c0bcd26eb14b7d41143c0b57f2fd6e99b844ae45fe7e5cdff20da567bf6b` and social-b `a7697a346a9046a32ec61bf098744018475d54abe06ef4ff410aeb9e91497acc`; each archive contains the four replaced source paths. PostgreSQL remains asynchronously streaming from A to B with the `social_b` slot active. No FE source patch applies. The existing live JS entry `/packs/index-CXLRR-ut.js` has SHA-256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153` on A, B, and public; direct and public frontend assets were unchanged.

R97 adds five reviewed SHA dispositions, one fresh patch review, and three implementations. The matrix is 2,023 total / 457 reviewed / 58 implemented / 1,566 remaining; Pleroma is 217 / 108 / 37 / 109.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 108 | 37 | 109 |
| **Total in scope** | **2,023** | **457** | **58** | **1,566** |




## R98 Pleroma #8043 per-status action rate limit, 2026-11-25

Reviewed [Pleroma PR #8043](https://git.pleroma.social/pleroma/pleroma/pulls/8043) once from the official patch. Its branch commit is 53b79781da17606afde107f46f552d63d6bb3470; merge commit 9e7bfbe16b0d3fd11ece0f388d2d7b99a5ee4b25 adds the second inventory disposition. Neither SHA nor the PR had a prior review receipt in the audit documents. The commit changes the :id selector to "id" in the favourite and reblog rate-limit plugs and adds an upstream regression test.

The defect depends on upstream StatusController retaining string-keyed conn.params with replace_params: false. Canonical StatusController runs Pleroma.Web.ApiSpec.CastAndValidate without that option. Its pinned OpenApiSpex default is replace_params: true, so the upstream string-key mismatch condition does not apply to this controller. No BE or FE source change is needed. No test was added or run, and no deployment was needed.

R98 adds two reviewed SHA dispositions, one fresh patch review, and zero implementations. The matrix is 2,023 total / 459 reviewed / 58 implemented / 1,564 remaining. Pleroma is 217 / 110 / 37 / 107; Mastodon is 459 / 102 / 2 / 357.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 110 | 37 | 107 |
| **Total in scope** | **2,023** | **459** | **58** | **1,564** |




## R99 Pleroma #8037 dependency screen, 2026-11-25

This PR was screened from the fixed official commit inventory and canonical dependency state before fetching its patch. Branch commits 385af2a4d16f75ff6349707e0cd2af79282d27ab and 524f67741eed016d171160e0a93379c4981cd714 update jose and Bandit respectively; merge commit 95e210646b553076d4168b075588bbbb684c3755 adds no unique behavior. Exact PR and SHA searches found no earlier review receipts.

The local mix.lock already resolves jose to 1.11.13. Bandit is not a direct dependency in mix.exs and has no selected package entry in mix.lock. The change does not apply, so the patch was not fetched. This is a three-SHA screened-only disposition, not a fresh patch review. No source, test, or deployment change was made.

R99 adds three reviewed SHA dispositions by early screen, zero fresh patch reviews, and zero implementations. The matrix is 2,023 total / 462 reviewed / 58 implemented / 1,561 remaining. Pleroma is 217 / 113 / 37 / 104; Mastodon remains 459 / 102 / 2 / 357.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 113 | 37 | 104 |
| **Total in scope** | **2,023** | **462** | **58** | **1,561** |




## R100 Pleroma #8039 shallow changelog fetch, 2026-11-25

Reviewed [Pleroma PR #8039](https://git.pleroma.social/pleroma/pleroma/pulls/8039) once from the official patch. Branch commit f26a760f86b9353ab27c1c1f692e246d47c1603d fetches the target branch at depth one without tags or blobs; merge commit a17da1a43156efe8cf904f1a612149633f095f6a adds no unique behavior. Exact PR and SHA receipt searches found no earlier review.

The same full target-branch fetch exists in canonical tools/check-changelog, so the optimization applies. The script now fetches just the target tip tree with depth one, no tags, and blob filtering, using the existing CI_MERGE_REQUEST_TARGET_BRANCH_NAME variable. It retains the existing changelog diff check. An empty changelog.d/unfathomably-ci-cheap-changelog-fetch.skip fragment satisfies the checker. Only CI tooling changed; no runtime BE or FE source changed, and no production deployment or tests were run. Targeted diff whitespace check passed.

R100 adds two SHA dispositions, one fresh patch review, and one implementation. The matrix is 2,023 total / 464 reviewed / 59 implemented / 1,559 remaining. Pleroma is 217 / 115 / 38 / 102.

## R101 Pleroma #8038 GIN search limit scope, 2026-11-25

Reviewed [Pleroma PR #8038](https://git.pleroma.social/pleroma/pleroma/pulls/8038) once from the official patch. Branch commit fa8541309c7fa0e45dd63ee71d054f8ab1da0369 scopes gin_fuzzy_search_limit to search queries; merge commit a9bea940a40a3ad778c06ea352c9d243e3177978 adds no unique behavior. Neither full SHA had a prior review receipt.

The upstream defect came from a global Repo connection parameter that also limited unrelated GIN scans. Canonical code has no such global setting. Its database_search.ex sets gin_fuzzy_search_limit to 0 transaction-locally inside the indexed search query, preserving exact search results while leaving other queries alone. The upstream fix does not apply, and its default limit of 500 would change local search behavior. No BE or FE source change, test, or deployment was needed.

R101 adds two SHA dispositions, one fresh patch review, and zero implementations. The matrix is 2,023 total / 466 reviewed / 59 implemented / 1,557 remaining. Pleroma is 217 / 117 / 38 / 100; Mastodon is 459 / 102 / 2 / 357.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 117 | 38 | 100 |
| **Total in scope** | **2,023** | **466** | **59** | **1,557** |




## R102 Pleroma #8035 quote entity screen, 2026-11-25

Screened Pleroma PR #8035 from the official commit inventory. Branch commit 3890fbc1277df31f51f705daebdb706d71f4184b and merge commit a019cb7466b3aa722bdcd32edb05cc616480a0c2 had no earlier SHA review receipts. The change adds a nested quote entity to Mastodon status responses.

Canonical StatusView already returns a visibility-checked nested quote, quote identifiers and URL, and the Status API schema documents the quote field. The equivalent behavior is present, so the patch was not fetched. This is a two-SHA screened-only disposition, not a patch review. No source or deployment change was needed.

R102 adds two screened SHA dispositions, zero fresh patch reviews, and zero implementations. The matrix is 2,023 total / 468 reviewed / 59 implemented / 1,555 remaining. Pleroma is 217 / 119 / 38 / 98.

## R103 Pleroma #8027 protocol-relative media proxy URLs, 2026-11-25

Reviewed [Pleroma PR #8027](https://git.pleroma.social/pleroma/pleroma/pulls/8027) once from the official patch. Feature commit `5cd6894a66aa8e7f8a7406cfc840aa4ee8403205`, changelog commit `0006a478bb031831961a2b488d809e8ff01b128c`, and merge commit `24738790c3b61ef90c7447437520913db958c4d2` had no earlier PR or full-SHA receipts. The changelog and merge commits add no unique runtime behavior.

The patch lets network-path URLs such as `//host/path` pass through the media proxy as HTTPS. Canonical `MediaProxy.url/1` and `preview_url/2` now normalize those inputs before applying the existing HTTP(S), local-host, and proxy-whitelist guards. The inline image scrubber uses the same normalization path. This is one implemented BE change; no FE source change applies. Added `changelog.d/network-path-media-proxy.fix`. No tests were added or run; the focused source whitespace check passed.

The R103 candidate has 1,858 deployable paths and differs from the R97 live baseline only at `lib/pleroma/web/media_proxy.ex` and `priv/scrubbers/media_proxy.ex`. Baseline manifest SHA-256 is `07a0a63907c385e2cfd524a40f3079607f02ce238a8b82c3328e4b46a5b2b1ec`; candidate SHA-256 is `697d25d77c50863cd11f93628d6a8ff78711cbdc02548e65f776097d285f243f`. The two-file overlay SHA-256 is `b5db0cca8eba360305a631a017aed68349e192b3a631f4a8ab07aa2f08c656fa`; the staging archive SHA-256 is `9290de5ccb69836517d2e7f40ad68846883d8949e2db1273f531e18c9dd8da98`.

Deployed social-b first at `2026-11-25T13:43:56Z`, then social-a at `2026-11-25T13:49:17Z`. Both production compiles passed with warnings as errors, the existing runtime HTML-selector check passed, and each live 1,858-path manifest matched the candidate. Both services are active and ready with two peers, healthy database, replicated media, and drain checks. Five direct readiness and public-health samples spanning `13:52:07Z` through `13:54:08Z` passed. Direct and public `/`, `/api/v1/instance`, and `/healthz` returned HTTP 200. No migration or social-data write occurred. The production warning captures contain only `-- No entries --`; compile logs have no warning/error matches.

The existing frontend JS `/packs/index-CXLRR-ut.js` remains unchanged at SHA-256 `e77071c106266db0e4af3c8cbc523d531698c1a76ef9fec9bc465d321ed54153` on social-a, social-b, and public. PostgreSQL remains out of recovery on the writer, with social-b streaming asynchronously and replay lag under 30 seconds. Retained two-file rollback archives verify at SHA-256 `d8e82e62cf55f923506fa961eded796317be7f5a08ae2eb412c2d4574a7d9b67` on social-a and `e542b0b3e7fccb286347397774291be843c061fc10bd89863676e13198595ab0` on social-b.

The staging helper printed its inherited R97 completion banner even though its deployment ID, archive hash, and all R103 content pins matched; the staged read-only preflight and both deployment receipts confirmed the R103 package. This banner did not affect the source rollout.

R103 adds three reviewed SHA dispositions, one fresh patch review, and one implementation. Since R97, there have been four fresh patch reviews (#8043, #8039, #8038, #8027) and two screened-only dispositions (#8037 and #8035). Four earlier redundant rereads remain excluded. Pleroma has supplied the most implemented adaptations by volume (39); Fedify is next (9). Pleroma's 39/122 yield is about 32%, versus Fedify's 9/31 at about 29%; Discourse ActivityPub is 1/3 on a much smaller cohort. Mastodon has yielded 2 adaptations from 102 reviewed SHAs. Discourse non-ActivityPub remains out of scope.

The matrix is 2,023 total / 471 reviewed / 60 implemented / 1,552 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 122 | 39 | 95 |
| **Total in scope** | **2,023** | **471** | **60** | **1,552** |

## R104 Pleroma SHA receipt reconciliation, 2026-11-25

The inventory contains six SHAs absent from the exact-SHA table but belonging to previously reviewed PRs. Exact PR-level receipts exist for #7994, #8067, #8069, #8071, and #8072, so none of these patches was fetched or reread. These are six SHA-to-prior-review mappings, zero fresh patch reviews, and zero new implementations.

| Commit SHA | Existing review disposition |
| --- | --- |
| `84aca82639f2e37d08cf3386e1d4ee4f0ed2263d` | #7994 merge; maps to the existing exact Home timeline review and native adaptation receipt. |
| `1093a8291e8fdfe54a6390e8dbab94d552f49b90` | #8067 merge; maps to the existing YouTube/oEmbed parser review. |
| `0671ab2a798028c14d8ef30ce73c7dd6f3f31077` | #8069 attachment type fallback; maps to the previously adapted missing/generic MIME handling. |
| `715c130d5dfd2e2df81f31bb3e4fbd9af9c3edb8` | #8069 missing media type inference; maps to the same prior parser review and adaptation. |
| `99cc947228e4762ba983c5e9951bd72fe6c0a235` | #8071 search migrator startup message; local BE has no matching migrator path. |
| `f0c99c0babcde3be2e856556faea0386fb77078e` | #8072 merge; maps to the existing ActivityPub Link attachment filtering review. |

R104 adds six reviewed SHA dispositions without reopening any patch. The matrix is 2,023 total / 477 reviewed / 60 implemented / 1,546 remaining; Pleroma is 217 / 128 / 39 / 89. Other project totals are unchanged.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 128 | 39 | 89 |
| **Total in scope** | **2,023** | **477** | **60** | **1,546** |

## R105 Pleroma #8020 literal filter phrases, 2026-11-25

Reviewed [Pleroma PR #8020](https://git.pleroma.social/pleroma/pleroma/pulls/8020) once from the official patch (SHA-256 `1df1f56a66d11cead17fede0bba4a92dbe7fb9fc8f1ef2f196a0da2c976c25cc`). Feature commits are `f975db87191fae2d1e40d8736d49434352a71344` and `422a1d1475bd3db41a05b1a36036f8ae0c27b3c9`; merge commit is `f4e8834e65d6d058c4a7d9571e322637241808b8`. Exact PR and SHA searches found no prior receipts.

The patch escapes each filter phrase before composing PostgreSQL and Elixir regexes, adds boundaries only at word-character edges, and honors `whole_word: false`. Canonical `Pleroma.Filter` already escapes phrases and uses the same behavior in `filter_pattern/2`; its boundary checks explicitly cover Unicode letters, numbers, and underscore. Existing `filter_matching_test.exs` covers non-whole-word matching and punctuation-leading literal phrases. No BE or FE source change applies, and no deployment was needed.

The upstream patch adds direct PostgreSQL `compose_regex` regression cases. The local matching tests do not directly exercise the PostgreSQL regex string. No test was added or run in this pass. R105 adds three reviewed SHA dispositions, one fresh patch review, and zero implementations. The matrix is 2,023 total / 480 reviewed / 60 implemented / 1,543 remaining; Pleroma is 217 / 131 / 39 / 86.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 131 | 39 | 86 |
| **Total in scope** | **2,023** | **480** | **60** | **1,543** |

## R106 receipt guard correction, 2026-11-25

- Pleroma #8023 was already screened: the earlier audit records that notification filtering handles missing content and links to `/pulls/8023`. The R106 guard checked `#8023` and full SHAs but missed that URL form, so I fetched the official patch and repeated the review. No new disposition is counted.
- The patch SHA256 was D21CAFF4857BAB4B35E6EA79E9782B1F7F30C3317C65139973A5C3D5C79C98E5. Canonical `lib/pleroma/notification.ex` already checks that content is binary before `Regex.match?`; the existing notification test covers related objects without content while filters exist. No source, changelog, or FE change was made, and no deployment occurred. The notification source SHA matches the R103 candidate manifest.
- Matrix unchanged: 2,023 total / 480 reviewed / 60 implemented / 1,543 remaining. Pleroma: 217 / 131 / 39 / 86.
- Before fetching any further patch, search for `#<id>`, `/pulls/<id>`, `/pull/<id>`, `/merge_requests/<id>`, full feature and merge SHAs, and SHA prefixes in all audit records.

## R107 Pleroma #8026 zero-dimension attachment guard, 2026-11-25

Reviewed [Pleroma #8026](https://git.pleroma.social/pleroma/pleroma/pulls/8026) once from its official patch (SHA-256 `B3930F376D2D5F7876576113A8F7F68B174B608A94264D17C21732A0F4134327`). Feature commits: `9443aba06ceed356fbafe869a5abb8a4ba0af510`, `283035ad4f9da126dae4205645662f3c83e6678a`; merge: `d54ff52691d7bbbd1d9923ae163d873119b9b37d`.

The patch guards attachment aspect-ratio generation against either zero dimension. Canonical `StatusView` already required `height > 0` and retained the dimensions-only fallback; it now also requires `width > 0`. Added `changelog.d/attachment-zero-width.fix`. No FE source change applies and no tests were added or run.

R107 staging failed before either container was staged because its archive omitted `release-pins.sha256`; neither service was drained or changed. R108 corrected the archive and deployed social-b at `2026-11-25T15:18:15Z`, then social-a at `2026-11-25T15:21:51Z`. Both production compiles with warnings as errors and runtime checks passed. Both nodes match the 1,858-path candidate manifest `c36818478e8b4bec5e0ab0ed27ea3456fa460cbad548f80fbc09eb879d4e9fe7`. Rollback archives on both nodes verify with SHA-256 `6388e77305408909d43cbd2cc80c8a82970eab56946ef68faa76330aca9812e6`.

Direct readiness, two-node connectivity, replicated media, PostgreSQL streaming, public instance/health reads, known profile/status ActivityPub HTML links, and frontend asset parity passed. Service journals contain no new warnings. No migration or user-visible write occurred.

R107 adds three reviewed SHA dispositions, one fresh patch review, and one implementation. Current matrix: 2,023 total / 483 reviewed / 61 implemented / 1,540 remaining. Pleroma is 217 / 134 / 40 / 83. Pleroma continues to lead useful adaptations, followed by Fedify (9) and Mastodon (2).

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 134 | 40 | 83 |
| **Total in scope** | **2,023** | **483** | **61** | **1,540** |

## R109 Pleroma #8025 early source screen, 2026-11-25

Screened official PR metadata for [Pleroma #8025](https://git.pleroma.social/pleroma/pleroma/pulls/8025). Branch commits: `555d93bc33aaca81212850d688952b29c5241f78`, `f5898ab0fb25cf1f7282fc7849303e0ec9696174`; merge: `7ccdd471349854794c3158b59ebe644dfbc13eff`. The expanded PR URL/full-SHA/prefix receipt scan found no previous disposition. No patch was fetched.

Canonical `Pleroma.User.Query` accepts `is_active`, binds its filter to `u`, and maps `deactivated: false` to the same active-user predicate. The familiar-follower query already filters active users. The patch would not change local behavior, so no code or tests were added and no deployment applies.

R109 adds three screened SHA dispositions, no fresh patch review, and no implementation. The matrix is 2,023 total / 486 reviewed / 61 implemented / 1,537 remaining; Pleroma is 217 / 137 / 40 / 80.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 137 | 40 | 80 |
| **Total in scope** | **2,023** | **486** | **61** | **1,537** |

## R110 Pleroma #8012 profile scope and HA rollout, 2026-11-25

Freshly reviewed official [Pleroma #8012](https://git.pleroma.social/pleroma/pleroma/pulls/8012) once. Feature SHA `530ae4b339f006f500ad2b736a1016c4b444f510`; merge SHA `6963c22fcf4c39329fe751b24ec90e9abd62264b`; patch SHA-256 `607cc23f8850f2801836c17f1966dd91eb6c3eb20c648131e2124113259ee35d`. The feature adds a `profile` OAuth scope for `GET /api/v1/accounts/verify_credentials`. The controller now permits `profile` or `read:accounts`; profile-only tokens receive public account fields, while `read:accounts` keeps the full owner response. Other account endpoints remain read-scoped.

Changed BE files: `lib/pleroma/web/mastodon_api/controllers/account_controller.ex`, `lib/pleroma/web/api_spec/operations/account_operation.ex`, `priv/gettext/en/LC_MESSAGES/oauth_scopes.po`, `priv/gettext/oauth_scopes.pot`, and `changelog.d/oauth-profile-scope.add`. No FE source change applies. No tests were added or run. Both nodes passed warnings-as-errors production compilation and runtime checks. The profile-only token behavior was not directly exercised on production.

Deployed social-b at `2026-11-25T16:30:18Z`, then social-a at `2026-11-25T16:33:15Z`. Candidate source manifest: `0eb3afa82f1cdad8f3403fdc63eaabbc17d3927843802b991d89104ff3423d3f` across 1,858 paths. Overlay SHA-256: `20e683e0cb69c83b1ac77c35de014880ff99e977ae08650214667bac846d9986`. Retained rollback archive SHA-256 values: social-a `4a4617e1becc83a0e44fc2ea3ff383edf5fca3e66ee308433e4ad4ed6df08aef`; social-b `9b7eabc6cdc5dbfb763d5e9fc4b132ae76e26c64e493156c6f39178331472777`.

Final checks passed for source parity, readiness, two peers, public instance and health reads, account reads, known profile/status ActivityPub HTML links, three frontend assets on both nodes, clean journals, and PostgreSQL writer/streaming-replica/active-slot state. Replay lag was below 5 ms. Temporary staging copies were removed; rollback archives remain. No migration or user-visible write occurred.

R110 adds two reviewed SHA dispositions, one fresh patch review, and one implementation. Current totals are 2,023 total / 488 reviewed / 62 implemented / 1,535 remaining. Pleroma is 217 / 139 / 41 / 78. Discourse non-ActivityPub remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 139 | 41 | 78 |
| **Total in scope** | **2,023** | **488** | **62** | **1,535** |

## R111 Pleroma #8016 and #8017 security release sync, 2026-11-25

Screened the official [Pleroma #8016](https://git.pleroma.social/pleroma/pleroma/pulls/8016) and [#8017](https://git.pleroma.social/pleroma/pleroma/pulls/8017) pages. #8016 updates Bandit from 1.13.1 to 1.14.0 and Hackney from 4.7.3 to 4.9.1 for a security release, fixes partial-body handling for truncated Hackney responses, and includes comment and release-preparation changes. #8017 is the clean merge of this release into `develop`. No patch was fetched.

The canonical BE already vendors Hackney 4.12.1, has Certifi 2.19.0, strips `partial` from Hackney's `{:error, {:closed, partial}}` result in `Pleroma.HTTP`, and selects `plug_cowboy` without a locked Bandit package. No BE or FE change, tests, or deployment apply.

New SHA dispositions: `90479b3415b6692cc5c903a606610a5371bf11fb`, `eabdde8a2086759c7f39976e3780974dc5196a9d`, `26486b041b577a5694684f3975736c839ee4ae5a`, `006ad1c7d07c8b3036ebb3a026a955cd4136d267`, `762058f2c5c0fa28aec13132bccd1ce454b9ff7a`, `15361ea91774a9c508535346b3aaea6143c758d0`, and `70f9b8542fbb40792b7426aebdeae60054b9f194`. SHA `48ec8518a31f61203d7e8726a4da0a7244fa5695` was already adapted and counted in an earlier review; it was not reread or counted twice.

R111 adds seven reviewed SHA dispositions from two source screens, with zero fresh patch reviews and zero implementations. Current totals are 2,023 total / 495 reviewed / 62 implemented / 1,528 remaining. Pleroma is 217 / 146 / 41 / 71. Discourse non-ActivityPub remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 146 | 41 | 71 |
| **Total in scope** | **2,023** | **495** | **62** | **1,528** |

## R112 Pleroma #8024 test stability, 2026-11-25

Receipt reconciliation found existing dispositions for Pleroma #8013, #8014, #8015, #8019, and #8022; these were not reopened or recounted. #8023 was already resolved as a duplicate screen in R106.

Reviewed [Pleroma #8024](https://git.pleroma.social/pleroma/pleroma/pulls/8024) once. Feature SHA `985ad29724636ae66ec217f4075aa992b0925e06`; merge SHA `d15e62fa0a527979e3033f6fac4e856d6fe1d6cd`. The patch replaces 80 ms and 50 ms test windows with 60-second windows where expiration is not under test. The canonical rate-limiter test had the same short windows, so those two test settings now use 60 seconds with rationale comments. Added empty `changelog.d/rate-limiter-test-flake.skip`. No tests were run, and no production deployment applies.

R112 adds two reviewed SHA dispositions, one fresh patch review, and one test-only implementation. Current totals are 2,023 total / 497 reviewed / 63 implemented / 1,526 remaining. Pleroma is 217 / 148 / 42 / 69. Discourse non-ActivityPub remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 102 | 2 | 357 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,023** | **497** | **63** | **1,526** |

## R114 Mastodon #41794 featured-tag partial removal, 2026-11-25

Screened Mastodon SHA `9bd703117f9945f9a3ac657ba045e2549898bfcc`, [PR #41794](https://github.com/mastodon/mastodon/pull/41794), after the expanded receipt search found no earlier disposition. It deletes only Mastodon's unused Rails/Haml `app/views/settings/featured_tags/_featured_tag.html.haml` partial. Canonical FE has no featured-tag editor; its only related reference is `max_featured_tags` in the instance schema. No patch was fetched, no source or tests changed, and no deployment applies.

R114 adds one screened SHA disposition, no fresh patch review, and zero implementations. Current totals are 2,023 total / 498 reviewed / 63 implemented / 1,525 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 459 | 103 | 2 | 356 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,023** | **498** | **63** | **1,525** |

## R115 Mastodon delta and frontend rollout, 2026-11-25

R115 reviewed the 18 commits from Mastodon head 2c32e501... through d396a98c329ad651beb9e8bd475649ab518e7b30; no new Pleroma commits were present. One translation improvement was adapted from 18a36b09e39529e683a3fe9352c906fd147d27d0. The eslint-plugin-jsdoc 65.5.2 refresh remains deferred under the local one-week minimum-age policy. The other 16 commits have no local change. Full SHA dispositions are in [UPSTREAM_MASTODON_DELTA_2026-11-25.tsv](UPSTREAM_MASTODON_DELTA_2026-11-25.tsv).

The FE build was completed once and deployed B then A. Both nodes are undrained and ready, the public health endpoint identified both, and direct/public route, asset, locale and API checks passed. Both nodes serve identical index, entry bundle, service-worker and Italian locale hashes. Scoped rollback archives remain verified at their per-node backup paths. No BE runtime change, migration or restart was needed.

Current totals are 2,041 total / 516 reviewed / 64 implemented / 1,525 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 477 | 121 | 3 | 356 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,041** | **516** | **64** | **1,525** |

By useful adaptations, Pleroma leads by volume with 42 of 148 reviewed commits (28.4%). Fedify contributed 9 of 31 (29.0%), a similar yield on a smaller corpus. Gancio contributed 6 of 38 (15.8%). Mbin contributed 3 of 14 (21.4%), and ActivityPub Discourse 1 of 3; those are smaller samples. Mastodon now has 3 of 121 (2.5%), including the new Italian translation. Bonfire, BookWyrm, NodeBB and Pixelfed have no implemented adaptations in this matrix.

The three ActivityPub Discourse commits remain closed at 3 reviewed / 1 implemented / 0 remaining. Non-ActivityPub Discourse stays out of scope.

## R116 Mastodon two-commit delta, 2026-11-25

Mastodon main advanced by two commits, from d396a98c329ad651beb9e8bd475649ab518e7b30 to 6c29cb4b9c1f8b3f9a1be23f0efb9c5ac64155a3. Both were reviewed and neither needs a local change. Pleroma develop remains at 8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6. No source or deployment change was made.

Current totals are 2,043 total / 518 reviewed / 64 implemented / 1,525 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 123 | 3 | 356 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **518** | **64** | **1,525** |

By useful adaptations, Pleroma leads by volume with 42 of 148 reviewed commits (28.4%). Fedify contributed 9 of 31 (29.0%), a similar yield on a smaller corpus. Gancio contributed 6 of 38 (15.8%). Mbin contributed 3 of 14 (21.4%), and ActivityPub Discourse 1 of 3; those are smaller samples. Mastodon has 3 of 123 (2.4%). Bonfire, BookWyrm, NodeBB and Pixelfed have no implemented adaptations in this matrix.

The three ActivityPub Discourse commits remain closed at 3 reviewed / 1 implemented / 0 remaining. Non-ActivityPub Discourse stays out of scope.

## R117 Mastodon #41789 Renovate grouping, 2026-11-25

Reviewed [Mastodon commit b9b2b42a1a31541ded146320f0f8de92ff290282](https://github.com/mastodon/mastodon/commit/b9b2b42a1a31541ded146320f0f8de92ff290282), PR #41789. Its patch groups patch and minor Renovate updates for `vitest` and `@vitest/*`. The canonical FE uses a minimal `renovate.json`, and `package.json` currently has one direct Vitest dependency with no direct `@vitest/*` packages, so the grouping has no effect on the current dependency set. No source change, test, build or deployment applies.

R117 adds one reviewed Mastodon commit and zero implementations. Current totals are 2,043 total / 519 reviewed / 64 implemented / 1,524 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 124 | 3 | 355 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **519** | **64** | **1,524** |

Pleroma remains the largest source of useful adaptations by volume at 42 of 148 reviewed commits (28.4%); Fedify has a similar yield at 9 of 31 (29.0%). Mastodon is 3 of 124 (2.4%). The four recorded duplicate rereads were one Mastodon commit and three Pleroma PRs; none of the three Discourse ActivityPub commits was reopened.

## R118 Mastodon #41792 server-check page title, 2026-11-25

Reviewed [Mastodon commit 5e5903e60bd770dcd45b0fb3a7a7b945a180cdf3](https://github.com/mastodon/mastodon/commit/5e5903e60bd770dcd45b0fb3a7a7b945a180cdf3), PR #41792. It adds an HTML document title to the Rails server-check page. The canonical FE has no matching server-check route; its nearest admin health view passes a label to the shared `Column`, which already sets the document title. No source change, test, build or deployment applies.

R118 adds one reviewed Mastodon commit and zero implementations. Current totals are 2,043 total / 520 reviewed / 64 implemented / 1,523 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 125 | 3 | 354 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **520** | **64** | **1,523** |

Pleroma remains the largest source of useful adaptations by volume at 42 of 148 reviewed commits (28.4%); Fedify has a similar yield at 9 of 31 (29.0%). Mastodon is 3 of 125 (2.4%).

## R119 Mastodon #41154 unused Rails test-file configuration, 2026-11-25

Reviewed [Mastodon commit bd1bcce9da973269199c71735b6bb45df5ef4a15](https://github.com/mastodon/mastodon/commit/bd1bcce9da973269199c71735b6bb45df5ef4a15), PR #41154. It removes Paperclip upload-path setup and RSpec cleanup for a Rails `spec/test_files` directory. The canonical BE/FE have no Paperclip or Rails test configuration; the sole local `test_files` identifier is an unrelated ExUnit fixture list. No source change, test, build or deployment applies.

R119 adds one reviewed Mastodon commit and zero implementations. Current totals are 2,043 total / 521 reviewed / 64 implemented / 1,522 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 126 | 3 | 353 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **521** | **64** | **1,522** |

Pleroma remains the largest source of useful adaptations by volume at 42 of 148 reviewed commits (28.4%); Fedify has a similar yield at 9 of 31 (29.0%). Mastodon is 3 of 126 (2.4%).

## R120 Mastodon #41660 IME composition guard, 2026-11-25

Reviewed [Mastodon commit db73b26491bcccf679967dd9bde1aeaa7b9e8b7a](https://github.com/mastodon/mastodon/commit/db73b26491bcccf679967dd9bde1aeaa7b9e8b7a), PR #41660. It prevents Enter from submitting a poll option while an input method editor is still composing. The local shared AutosuggestInput already handled key code 229; adding nativeEvent.isComposing closes the same gap for poll answers and other autosuggest inputs. The FE changelog records the fix. No BE source change.

R120 adds one reviewed Mastodon commit and one implementation. Current totals are 2,043 total / 522 reviewed / 65 implemented / 1,521 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 127 | 4 | 352 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **522** | **65** | **1,521** |

Pleroma remains the largest source by adaptation count at 42 of 148 reviewed commits (28.4%). Discourse ActivityPub has the highest share at 1 of 3 (33.3%) on a small cohort; Fedify contributes 9 of 31 (29.0%) across a larger cohort. Mastodon now has 4 of 127 (3.1%). Non-ActivityPub Discourse stays excluded.
## R121 Mastodon #41203 redundant automated-account guard, 2026-11-25

Reviewed [Mastodon commit 99c631716aa6ab37712014061d11e9fceb011ee6](https://github.com/mastodon/mastodon/commit/99c631716aa6ab37712014061d11e9fceb011ee6), PR #41203. Mastodon already excludes Application and Service actors from its prune query, making the removed bot check redundant. Pleroma has no equivalent accounts-prune CLI; its stale-actor worker has distinct retention rules for service actors with remote posts. No local behavior needs changing.

R121 adds one reviewed Mastodon commit and zero implementations. Current totals are 2,043 total / 523 reviewed / 65 implemented / 1,520 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 128 | 4 | 351 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **523** | **65** | **1,520** |

Pleroma remains the largest source by adaptation count at 42 of 148 reviewed commits (28.4%). Discourse ActivityPub has the highest share at 1 of 3 (33.3%) on a small cohort; Fedify contributes 9 of 31 (29.0%) across a larger cohort. Mastodon has 4 of 128 (3.1%). Non-ActivityPub Discourse stays excluded.
## R122 Mastodon #41683 i18n task matcher, 2026-11-25

Reviewed [Mastodon commit a2f7cc43b0f2f226985aaf248b89cb1b37072f3b](https://github.com/mastodon/mastodon/commit/a2f7cc43b0f2f226985aaf248b89cb1b37072f3b), PR #41683. It enables Mastodon’s Ruby i18n-tasks AST matcher for mailer subjects and narrows ignore patterns for dynamic keys. The canonical BE uses Gettext and the FE uses FormatJS with a different locale checker; there is no matching configuration or behavior to port. No local change applies.

R122 adds one reviewed Mastodon commit and zero implementations. Current totals are 2,043 total / 524 reviewed / 65 implemented / 1,519 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 129 | 4 | 350 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **524** | **65** | **1,519** |

Pleroma remains the largest source by adaptation count at 42 of 148 reviewed commits (28.4%). Discourse ActivityPub has the highest share at 1 of 3 (33.3%) on a small cohort; Fedify contributes 9 of 31 (29.0%) across a larger cohort. Mastodon has 4 of 129 (3.1%). Non-ActivityPub Discourse stays excluded.
## R123 Mastodon #41749 unused CSS selectors, 2026-11-25

Reviewed [Mastodon commit edf6e6d19ad3658bdb8c28b3fcdb92a2302cbdff](https://github.com/mastodon/mastodon/commit/edf6e6d19ad3658bdb8c28b3fcdb92a2302cbdff), PR #41749. It removes unused Sass rules for report, moderation, sign-in and navigation elements. The matching selectors and markup do not exist in canonical FE, which uses different component and utility classes. No local change applies.

R123 adds one reviewed Mastodon commit and zero implementations. Current totals are 2,043 total / 525 reviewed / 65 implemented / 1,518 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 130 | 4 | 349 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **525** | **65** | **1,518** |

Pleroma remains the largest source by adaptation count at 42 of 148 reviewed commits (28.4%). Discourse ActivityPub has the highest share at 1 of 3 (33.3%) on a small cohort; Fedify contributes 9 of 31 (29.0%) across a larger cohort. Mastodon has 4 of 130 (3.1%). Non-ActivityPub Discourse stays excluded.
## R124 Mastodon #41662 Rolldown Linux build compatibility, 2026-11-25

Reviewed [Mastodon commit e354b251b5901f5576fb8b5da3625bfa52d67451](https://github.com/mastodon/mastodon/commit/e354b251b5901f5576fb8b5da3625bfa52d67451), PR #41662. Vite ^8.3.8 was already present in canonical FE. The local adaptation resolves the existing Rolldown ~1.2.18 range to 1.2.19 and includes its optional wasm32-WASI binding metadata. This carries the upstream Linux x64 GNU older-CPU fix into our GitLab CI toolchain.

The build passed under Node 26.12.1 and Vite 8.3.8. Comparing the temporary 1,987-file output with the existing dist found that all 1,324 non-source-map files were byte-identical; 663 source maps changed. No runtime frontend assets changed, so no HA artifact rollout was needed.

R124 adds one reviewed Mastodon commit and one implementation. Current totals are 2,043 total / 526 reviewed / 66 implemented / 1,517 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 131 | 5 | 348 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **526** | **66** | **1,517** |

Pleroma leads by adaptation count at 42; Fedify contributes 9, Gancio 6, Mastodon 5, Mbin 3 and Discourse ActivityPub 1. Discourse ActivityPub has the highest share at 1/3 (33.3%), on only three commits. Fedify follows at 9/31 (29.0%), then Pleroma at 42/148 (28.4%). Mastodon now stands at 5/131 (3.8%). Non-ActivityPub Discourse remains excluded.
## R125 Mastodon #41761 invalid JSON on redirect pages, 2026-11-25

Reviewed [Mastodon commit 12e9c0df0c79f1035bbbfffdc92abef0c2577252](https://github.com/mastodon/mastodon/commit/12e9c0df0c79f1035bbbfffdc92abef0c2577252), PR #41761. Mastodon constrains its /redirect/account, /status and /collection pages to HTML. Canonical BE has no equivalent route family; its profile and feed paths negotiate JSON explicitly, and unimplemented API paths return JSON 404s. No route change applies.

## R126 Mastodon #41767 regional locale names, 2026-11-25

Reviewed [Mastodon commit 8f5b46c5bbcdb899dfc1ee85978230e661d91354](https://github.com/mastodon/mastodon/commit/8f5b46c5bbcdb899dfc1ee85978230e661d91354), PR #41767. FE translation labels already call Intl.DisplayNames with the language tag, so regional codes receive a human-readable name; no local static locale map is needed. The BE's three-letter book-language mapping is separate from display names for UI locales. No code change applies.

## R127 Mastodon #41783 ESLint dependency refresh, 2026-11-25

Reviewed [Mastodon commit 5ff75a09130eaad1a066715e37426af4004307cf](https://github.com/mastodon/mastodon/commit/5ff75a09130eaad1a066715e37426af4004307cf), PR #41783. Updated the canonical FE's eslint-plugin-jsdoc from 65.4.5 to 65.4.10 and @typescript-eslint/parser plus eslint-plugin from 8.72.1 to 8.73.0. The package manifest retains its existing semver-range conventions. ESLint 10.14.0 and eslint-plugin-formatjs 8.1.4 were already current; Mastodon's Storybook lint plugin is not present. yarn install --immutable --mode=skip-build passed, with the pre-existing ESLint peer warning. No runtime assets changed.

## R128 Mastodon #41777 Playwright update, 2026-11-25

Reviewed [Mastodon commit a3093ac18902ceefeddd3c266ae9d0b729f2f34f](https://github.com/mastodon/mastodon/commit/a3093ac18902ceefeddd3c266ae9d0b729f2f34f), PR #41777. The Ruby Playwright client and JavaScript Playwright package do not map to this Elixir BE or FE, which has no Playwright dependency. No local update applies.

## R129 Mastodon #41409 moderation action page, 2026-11-25

Reviewed [Mastodon commit 59e42a488c7adac8fc97e501c8882596e57b2e23](https://github.com/mastodon/mastodon/commit/59e42a488c7adac8fc97e501c8882596e57b2e23), PR #41409. The upstream form depends on Mastodon warning presets, account silencing/suspension, report closure and email-notification options. Our FE has separate deactivate/delete confirmations with their own reversible/irreversible warnings; the BE has no equivalent preset action model. No safe UI behavior to port.

## R130 Mastodon #41426 FormatJS unplugin update, 2026-11-25

Reviewed [Mastodon commit 4a082a2fd619011f7fa66cb15a549ea2fe0ad876](https://github.com/mastodon/mastodon/commit/4a082a2fd619011f7fa66cb15a549ea2fe0ad876), PR #41426. This FE does not use @formatjs/unplugin; its extraction and compilation scripts call the FormatJS CLI. No package update applies.

R130 adds six reviewed Mastodon commits and one implementation. Current totals are 2,043 total / 532 reviewed / 67 implemented / 1,511 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 137 | 6 | 342 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **532** | **67** | **1,511** |

Pleroma leads by adaptation count at 42; Fedify contributes 9, Gancio 6, Mastodon 5, Mbin 3 and Discourse ActivityPub 1. Discourse ActivityPub has the highest observed share at 1/3 (33.3%) on only three commits. Fedify is 9/31 (29.0%), Pleroma 42/148 (28.4%), and Mastodon 6/137 (4.4%). Non-ActivityPub Discourse remains excluded.
## R131 Mastodon #41785 navigation design fixes, 2026-11-25

Reviewed [Mastodon commit 4952cacc30544ffc09a61f553b65fa36d1ba8bc2](https://github.com/mastodon/mastodon/commit/4952cacc30544ffc09a61f553b65fa36d1ba8bc2), PR #41785. These refinements target Mastodon's navigation panel and lockup; canonical FE uses a mobile drawer and separate account header, so no component-level change applies.

## R132 Mastodon #41784 Storybook dependency refresh, 2026-11-25

Reviewed [Mastodon commit 234e91f4f44faa6865c3472db14ff011625404b3](https://github.com/mastodon/mastodon/commit/234e91f4f44faa6865c3472db14ff011625404b3), PR #41784. Storybook and Chromatic dependencies are absent from canonical FE. No package update applies.

## R133 Mastodon #41782 advanced navigation state, 2026-11-25

Reviewed [Mastodon commit 6799be894527746d91113503fe1a8cdf2a2efc19](https://github.com/mastodon/mastodon/commit/6799be894527746d91113503fe1a8cdf2a2efc19), PR #41782. The FE does not have a persisted collapsed advanced navigation panel or a multi-column mode. Its sidebar is an open/close drawer, so the storage-key split is not applicable.

## R134 Mastodon #41781 profile action button sizing, 2026-11-25

Reviewed [Mastodon commit bed6dd747b1ea219f9aba1350b0cc258ba2516f0](https://github.com/mastodon/mastodon/commit/bed6dd747b1ea219f9aba1350b0cc258ba2516f0), PR #41781. Mastodon's breakpoint-driven account-header size changes do not align with our separate action, subscription and icon-button components. No responsive styling was changed.

## R135 Mastodon #41780 add to custom feed after follow request, 2026-11-25

Reviewed [Mastodon commit 93bb496b4bab63c4b0f506681ec5a439546e63a3](https://github.com/mastodon/mastodon/commit/93bb496b4bab63c4b0f506681ec5a439546e63a3), PR #41780. Pleroma API-family list controls already allow list membership for non-followed accounts, including pending follow requests. The upstream behavior is already covered.

## R136 Mastodon #41779 multi-column scrollbar gutter, 2026-11-25

Reviewed [Mastodon commit 4a27f9306eb5d7a869244cedb1856e61e93f70d0](https://github.com/mastodon/mastodon/commit/4a27f9306eb5d7a869244cedb1856e61e93f70d0), PR #41779. Canonical FE has no Mastodon multi-column layout class or matching scrollbar gutter rule. No CSS change applies.

R136 adds six reviewed Mastodon commits and zero implementations. Current totals are 2,043 total / 538 reviewed / 67 implemented / 1,505 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 143 | 6 | 336 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **538** | **67** | **1,505** |

Pleroma leads by adaptation count at 42; Fedify contributes 9, Gancio 6, Mastodon 5, Mbin 3 and Discourse ActivityPub 1. Discourse ActivityPub has the highest observed share at 1/3 (33.3%) on only three commits. Fedify is 9/31 (29.0%), Pleroma 42/148 (28.4%), and Mastodon 6/143 (4.2%). Non-ActivityPub Discourse remains excluded.

## R149 Mastodon commit review checkpoint, 2026-11-25

Reviewed Mastodon R137-R149 after checking full SHA and PR receipts. All 13 were unique in-scope commits. R149 implemented a FE-only Stylelint 18 and standard SCSS config update; R137, R144 and R148 were already at the upstream versions; the other nine were not applicable to our runtimes, config or locale keys. `yarn install --immutable --mode=skip-build` and the FE style lint completed on Node 26.12.1 / Yarn 4.18.1. The existing ESLint peer warning remains. No tests or production build were run. No runtime assets changed, so neither social-a nor social-b needed a rollout for this developer-tool change.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 156 | 7 | 323 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **551** | **68** | **1,492** |

Pleroma remains the largest source by adaptation count at 42. Fedify contributes 9 from a larger reviewed sample, and Mastodon now contributes 7. Discourse ActivityPub still has the highest observed proportion at 1/3 (33.3%) on only three commits. Mastodon is 7/156 (4.5%), Fedify 9/31 (29.0%), and Pleroma 42/148 (28.4%). Non-ActivityPub Discourse remains excluded.

## R158 Mastodon commit review checkpoint, 2026-11-25

Reviewed Mastodon R150-R158 after full SHA and PR receipt checks; all nine were unique. These were either Mastodon-only CI workflow digests, Ruby Rails dependencies, translations with different message IDs, or navigation/composer UI patterns not present in FE. No source implementation was needed. No tests, build or deployment were run in this batch.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 165 | 7 | 314 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **560** | **68** | **1,483** |

Pleroma remains the largest source by adaptation count at 42. Fedify contributes 9 from a larger reviewed sample, and Mastodon contributes 7. Discourse ActivityPub has the highest observed proportion at 1/3 (33.3%) on only three commits. Mastodon is 7/165 (4.2%), Fedify 9/31 (29.0%), and Pleroma 42/148 (28.4%). Non-ActivityPub Discourse remains excluded.

## R166 Mastodon commit review checkpoint, 2026-11-25

Reviewed Mastodon R159-R166 after checking every full SHA and PR number against the audit, matrix and continuity receipts; all eight were new. R159 adapts a larger hit target to the existing announcement pager. R160-R166 either already match local behavior or depend on Mastodon-only components, release metadata, Ruby runtime or styles. The R159 build passed, but HA activation is on hold because the full artifact differs from live R120 by 802 added paths and 81 replacements. Only social-b was prepared; no live files changed.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 173 | 8 | 306 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **568** | **69** | **1,475** |

Pleroma leads by adaptation count at 42; Fedify contributes 9, Gancio 6, Mastodon 8, Mbin 3 and Discourse ActivityPub 1. Discourse ActivityPub has the highest observed share at 1/3 (33.3%) on only three commits. Fedify is 9/31 (29.0%), Pleroma 42/148 (28.4%), and Mastodon 8/173 (4.6%). Non-ActivityPub Discourse remains excluded.

## R174 Mastodon commit review checkpoint, 2026-11-25

Reviewed Mastodon R167-R174 after checking all eight SHA and PR receipts against the audit, matrix and continuity notes; all eight were new. R174 fixes a real content-warning submission gap by combining the warning and media-sensitive flags in the request. R167's thread-wide reveal control needs new state propagation across locally virtualized thread cards; R168-R173 have no matching local action, server setting, dependency or desktop navigation model. No tests were run. No backend commit was implemented in this batch.

The latest R159-R174 FE build passed, but activation is still on hold. It packages the current canonical FE tree, which differs from deployed R120 by 802 added paths and 81 replacements. A rollback was prepared on social-b, but neither node was drained and no live files were changed. The requested deployment scope is being clarified.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 181 | 9 | 298 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **576** | **70** | **1,467** |

Pleroma remains the largest source of implemented changes at 42/148 (28.4%). Fedify is 9/31 (29.0%), Gancio 6/38 (15.8%), Mastodon 9/181 (5.0%), Mbin 3/14 (21.4%), and Discourse ActivityPub 1/3 (33.3%). The three-commit Discourse sample is too small to treat its rate as representative. Non-ActivityPub Discourse remains excluded.

## R182 Mastodon commit review checkpoint, 2026-11-25

Reviewed Mastodon R175-R182 after SHA and PR receipt checks against the audit and matrix; all eight were new. R177 updates the existing Sass tool. R180 adapts Mastodon's Safari-safe UTS58 regex guard to the same package used by local compose URL counting. The other six were translation-only, outside local dependencies/workspaces, already covered by local form or direct-message behavior, or depended on an unsupported actor field. FE immutable install and production build passed; no tests were run.

The R182 production build contains 1,981 release paths. Against live R120 it has 802 added paths, 87 replacements, 1,092 identical paths and 802 paths to remove. The R159 artifact and deploy script remain staged on both nodes; social-b has the prepared rollback backup. No node was drained, and no live files changed. The new R182 artifact is not staged while the deployment scope is being clarified.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 189 | 11 | 290 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **584** | **72** | **1,459** |

Pleroma remains the largest source by implemented count at 42/148 (28.4%). Fedify contributes 9/31 (29.0%), Gancio 6/38 (15.8%), Mastodon 11/189 (5.8%), Mbin 3/14 (21.4%), and Discourse ActivityPub 1/3 (33.3%). The small Discourse ActivityPub sample is not representative. Non-ActivityPub Discourse remains excluded.
<!-- end of UPSTREAM_MATRIX_FOLLOWUP_2026-11-23.md -->


## R190 Mastodon commit review checkpoint, 2026-11-25

Reviewed R183-R190 after checking all eight full SHAs and PR numbers against the recorded receipts. All eight were fresh. None adds a source implementation in this batch.

- R183 [#41721](https://github.com/mastodon/mastodon/commit/2006e1b06eadf6f2b233ff840793964462777ba5) redesigns Mastodon's content-warning composer and media presentation. Its submit expression uses sensitive AND spoiler, which predates R174. Canonical FE already has the later safe submit rule sensitive OR spoiler from R174; that rule stays. The remaining UI changes have no matching local component flow.
- R184 [#41720](https://github.com/mastodon/mastodon/commit/a357407bb1bb8e878f4a6e406ea309058b8dd4d7) updates Ruby ipaddr in Gemfile.lock. Canonical BE and FE have no Ruby dependency to update.
- R185 [#41719](https://github.com/mastodon/mastodon/commit/a02f5137b7eee77a60b2fa3e5ffaee38e313dfab) is a Crowdin batch across Mastodon's locale catalogs. Canonical FE uses different FormatJS message catalogs; the batch was not copied.
- R186 [#41725](https://github.com/mastodon/mastodon/commit/ba282c5f530b9a9777413b1afdd23e43788f0ebd) changes the status-page action label from Bookmark to Save post. Canonical FE uses one shared bookmark action and message across status menus; a single-label rename would not map to this status-page-specific change.
- R187 [#41724](https://github.com/mastodon/mastodon/commit/a29dcd8474ba9ec537eda3803db66ea7bcbc8b9f) restores a gallery-level Show media control for Mastodon's filter-warning flow. Canonical FE already puts a Show Content control in the shared sensitive overlay and passes its visibility state into MediaGallery. Mastodon's separate filter-warning state has no local counterpart.
- R188 [#41713](https://github.com/mastodon/mastodon/commit/4e9a7667927253a22290fde0f8d5ec7337ecf5d2) makes poll answer maxlength follow server configuration. Canonical FE already reads max_characters_per_option from instance configuration and passes it to each poll input.
- R189 [#41715](https://github.com/mastodon/mastodon/commit/43126b21dbb21fefe2e61849372bcf5375720507) rebuilds Mastodon's floating, minimizable composer around a centered desktop overlay. Canonical FE opens a standard centered ComposeModal and has no matching floating/minimized composer state.
- R190 [#41690](https://github.com/mastodon/mastodon/commit/85239dd68c967249d78fa40923d558d3098145a3) restyles Mastodon's Rails admin layout and selectors. Canonical FE admin uses its own Column, AdminTabs, and utility classes; the changed selectors and Haml layout are absent.

The matrix arithmetic check found one older attribution error: Mastodon R127 #41783 was counted in the aggregate implementation total when its lint dependencies were updated, but omitted from the Mastodon project cell from R130 onward. The historical per-project rows from R130 through R182 are corrected in the matrix history above; the aggregate implementation total is unchanged.

R183-R190 add eight reviewed Mastodon commits and zero implementations. Current corrected totals are 2,043 total / 592 reviewed / 72 implemented / 1,451 remaining. Mastodon is 479 / 197 / 11 / 282.

## R198 Mastodon review and FE rollout checkpoint, 2026-11-25

R191-R198 are eight fresh Mastodon commits; R193 adapts Web Share behavior so canonical FE sends only the post URL. The remaining seven either already match local behavior or depend on Mastodon's navigation, page layout or locale catalog. This brings the matrix to 2,043 total / 600 reviewed / 73 implemented / 1,443 remaining.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 205 | 12 | 274 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **600** | **73** | **1,443** |

Pleroma has produced the most adaptations by volume: 42/148 (28.4%). Fedify has a similar yield across a smaller but meaningful reviewed set: 9/31 (29.0%). Gancio is 6/38 (15.8%), Mbin 3/14 (21.4%) and Mastodon 12/205 (5.9%). Discourse ActivityPub is 1/3 (33.3%), a sample too small to compare reliably. Non-ActivityPub Discourse remains excluded.

The canonical FE R198 artifact was deployed to social-b, then social-a, from the same archive. Archive SHA-256: `2ad452b0bc08515f327a12ef8257e1c2a696e68eb511bb9712b25c0893da6d1d`; manifest SHA-256: `0ede67fe0bc99898e949fa476073922931c06e530febcee34ea6ad96a8592082`. Each live root matches all 1,981 manifest paths and 40,471,077 payload bytes. Both nodes and the public site returned HTTP 200 for the entry page, deep route, service worker, both entry bundles, API and health routes; raw entry and service-worker hashes match the artifact. Both nodes are undrained and ready after rollout. Journal review found zero HTTP 500s, static 404/410 misses or controller errors; observed 503s were `/readyz` while that node was intentionally drained. No backend code or service restart was part of this FE deployment, and no tests were run.

Scoped rollback archives remain on both nodes (158,369 bytes each): social-a SHA-256 `252209691eee0ac5c2bd6bd2757ffc2254dbd0541ac9fcb9f906997dd590808e`; social-b SHA-256 `4ceb23f2eaeb0efd2043dcc3275e6d0f3862b5e205820e1146b832a8a5a0d3bb`. Staged deployment copies were removed after verification.

## R210 Mastodon review and rollback checkpoint, 2026-11-26

Reviewed the 12 fresh Mastodon commits R199-R210 after SHA, PR and URL receipt checks. R204's short-lived `parentItem` adaptation did not affect production status pages because static FE metadata is disabled and existing routes serve the SPA. The trial was reverted on social-b, was never installed on social-a, and is not counted as an implementation. The remaining 11 commits have no applicable local behavior or dependency to port. No source change remains from this batch.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 479 | 217 | 12 | 262 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 217 | 148 | 42 | 69 |
| **Total in scope** | **2,043** | **612** | **73** | **1,431** |

Pleroma has produced the most adaptations by volume at 42/148 (28.4%). Fedify has the strongest yield among the larger reviewed samples at 9/31 (29.0%). Gancio is 6/38 (15.8%), Mbin 3/14 (21.4%), and Mastodon 12/217 (5.5%). Discourse ActivityPub is 1/3 (33.3%), but that three-commit sample is too small for a stable comparison. Non-ActivityPub Discourse remains excluded.

The full canonical FE R198 artifact remains deployed on social-b and social-a: archive SHA-256 `2ad452b0bc08515f327a12ef8257e1c2a696e68eb511bb9712b25c0893da6d1d`, manifest SHA-256 `0ede67fe0bc99898e949fa476073922931c06e530febcee34ea6ad96a8592082`. Direct GETs of `/index.html` and `/sw.js` from both node listeners match the artifact hashes `3f62fa5a9a6a9f100dd11be08033a72b80b865b6d69a08ca76964c2831ee3f2f` and `13822897e8185bdad740f5e2350435c046ec2d119beef2e9cc6427a5f52aca44`. The app root `/` returns a separate 200 HTML response from Cowboy with private revalidation headers, so its response body is not the static `index.html` hash comparison. Both BE services are active, `/healthz` returns HTTP 200, `/readyz` is ready with 2/2 cluster peers, and the restored SchemaOrg source SHA-256 `c2f9e1ad6ce538fac415d6971ef5dec47e66b1602e3fe4674fcaffffa85c70aa` matches on both. R204 temporary staging files and directories were removed. The social-b rollback archive remains verified at SHA-256 `52130e5c4e01acf548307e8e6e39c7f1291190247be68871cf8fc69b7876e2c2`.

No tests were run. The restored BE source passed formatting and the deployment-time compile/runtime checks recorded in the audit entry. Continue with the next unreviewed inventory item after full-SHA, PR and URL deduplication.

## R268 Mastodon and Pleroma review and rollout checkpoint, 2026-11-29

The R211-R268 cohort added 58 unique reviews: 55 Mastodon and three Pleroma. Two changes were implemented: R231 responsive modal action wrapping from Mastodon #41919, and R266's account email-language preference from Pleroma #8074. The full commit ledger is [UPSTREAM_MASTODON_PLEROMA_DELTA_2026-11-29.tsv](UPSTREAM_MASTODON_PLEROMA_DELTA_2026-11-29.tsv); detailed implementation and rollout evidence is in [UPSTREAM_MASTODON_PLEROMA_AUDIT_2026-11-23.md](UPSTREAM_MASTODON_PLEROMA_AUDIT_2026-11-23.md).

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 272 | 13 | 262 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **670** | **75** | **1,431** |

Pleroma remains the most useful source by implementation count: 43 of 151 reviewed commits (28.5%). Fedify has a similar implementation rate at 9 of 31 (29.0%) but fewer adaptations. Mastodon is 13 of 272 (4.8%); this cohort still yielded a useful responsive modal fix. The one-commit-per-project yield in this cohort is too small to change that overall comparison. Non-ActivityPub Discourse is outside the denominator.

Both BE changes and the full canonical FE artifact are deployed on social-b and social-a. Both nodes and the public site passed the recorded read-only route and readiness checks. No tests were run. The BE rollout only overlaid the four reviewed files because wider canonical/live source parity remains unresolved; this checkpoint claims delivery of the reviewed changes, not full BE source parity.
## Post-R268 review-state confirmation, 2026-11-29

The official Mastodon and Pleroma branch heads are unchanged from R268, so this check adds no fresh commit review. Inventory commit `ae95d7a321b2604b0bc69fcdafcfb4e5ba4ba6a8` maps to the already reviewed Pleroma #8062 merge `750047fd12dcc16cc9f78257dd6a2fb8f538c40d`; it is not counted again. The feature patch was fetched before that existing PR receipt was recognized. Local StatusView already suppresses repeats whose parent Create activity is missing. No source change or new implementation resulted. The matrix counts above remain unchanged.

The full canonical FE artifact authorized by the user was already deployed in `uf-upstream-r211-r268-20261129T0202Z`. Direct A/B checks confirm both nodes are ready with two peers and serve matching entry and service-worker bytes. Detailed hashes and the receipt correction are in the upstream audit above.

## Pleroma receipt-join checkpoint, 2026-11-29

The new [Pleroma SHA/PR crosswalk](UPSTREAM_PLEROMA_SHA_PR_CROSSWALK_2026-11-29.tsv) maps the 217 saved Pleroma SHAs to 52 PR histories. Receipt checks found prior work for all three apparent candidate PRs #8029, #8040, and #8065; none was reopened. Their 32 crosswalk rows now carry prior-receipt statuses, with the #8065 merge SHA directly linked to its review record.

The SHA-prefix search matched 125 rows; 92 did not have a SHA-prefix reference. Eleven of those are first-parent PR merge rows with PR-level references. The 148 reviewed count stored before R266-R268 is not yet fully joined to exact rows: twelve rows remain unexplained by this receipt join. Keep the recorded Pleroma count at 220 total / 151 reviewed / 43 implemented / 69 remaining, and treat 69 as arithmetic until the 12-row gap and exact remainder are reconciled. No new review, implementation, test, build, or deployment occurred in this checkpoint.

## R269 Mastodon #41306 early dependency screen, 2026-11-29

Mastodon commit 2bc820fb8426465a4e8c33df3bb3ae415cf2b12f changes one project file to update pghero. No earlier SHA, PR, or URL receipt was found. The local BE/FE manifests have no pghero dependency; upstream uses the Ruby gem through its Rails admin route. Screened as inapplicable without fetching the patch or changing source.

This adds one explicit disposition and no implementation. Mastodon is 534 / 273 / 13 / 261. Overall scope is 2,101 / 671 / 75 / 1,430. Non-ActivityPub Discourse remains excluded. No tests, build, or deployment were run.

## R270 Mastodon #41304 locale review, 2026-11-29

Reviewed 97d0e65bd9036f7ce0a423b13bd667cb515bd42f (PR #41304). Its 32-file Crowdin sync changes seven frontend locale JSON catalogs plus Rails locale data. The exact SHA, short SHA, PR, URL, and subject had no earlier receipt. Three frontend message IDs overlap canonical English: Bengali account.follows_you and Italian account.copy/status.copy. Italian account.copy already matched. Canonical FE now uses the more respectful Bengali follows-you wording and clearer Italian copy-post-link wording in src/locales/bn.json and src/locales/it.json, with both changes recorded in CHANGELOG.md. The remaining translations have no local message ID or belong to Rails.

Current matrix:

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 274 | 14 | 260 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **672** | **76** | **1,429** |

Pleroma contributes the most useful adaptations by count (43). Among platforms with at least 30 reviewed commits, Fedify has the highest implementation share (9/31, 29.0%), narrowly above Pleroma (43/151, 28.5%). Discourse ActivityPub is 1/3 (33.3%), but its three-commit sample is too small for a stable rate comparison. Gancio is 6/38 (15.8%), Mbin 3/14 (21.4%), and Mastodon 14/274 (5.1%) after this locale adaptation. Pleroma's 69 remaining is an arithmetic remainder, not a verified unique queue, until its twelve-row receipt join gap is resolved. Non-ActivityPub Discourse is outside this matrix.

The canonical FE build passed with Node 26.12.1 and Yarn 4.18.1. The 1,982-path package (manifest SHA-256 `5f64eac7cc0219ad8fc768abadc09f6bea2f26a26d2211fe6e747c08a86306a7`, archive SHA-256 `69c9feb1ebddc7b74498102136085a0548b697c3ac00b79d09bf5dbe154d9a0e`) was deployed social-b first, then social-a, under `uf-upstream-r270-20261129T0509Z`. Direct A/B/public checks passed for the manifest-backed `/index.html`, rendered root and its expected entry, JavaScript and service-worker assets, deep route, instance API, health, and readiness. The root response differs from the static index response; the verifier now checks each according to its role. Both nodes ended ready with two connected nodes. The journal scan found no HTTP 500, static-file miss, controller failure, or error-level entries. Scoped rollback archives remain verified; temporary stages and upload copies were removed. No backend restart, migration, or tests were run. Detailed hashes are recorded in the upstream audit.

## R271-R277 Mastodon review, 2026-11-29

Seven unique Mastodon commits were dispositioned after full SHA, short SHA, PR, URL, and subject receipt checks. R271 #41327, R272 #41281, and R273 #41284 are Mastodon-specific composer, theme, and hashtag-column behavior with no local counterpart. R275 #41290 and R276 #41285 are already handled by local preview-card and muted-status/hotkey behavior. R277 #41311 was screened early because canonical FE already uses patched `@agulbra/uts58` 0.2.6, newer than upstream 0.2.5. R274 #41289 yielded one useful adaptation: local profile follow and message controls now keep their intended width in the flex action row. The commit-by-commit ledger is in [UPSTREAM_MASTODON_PLEROMA_DELTA_2026-11-29.tsv](UPSTREAM_MASTODON_PLEROMA_DELTA_2026-11-29.tsv), with details in [UPSTREAM_MASTODON_PLEROMA_AUDIT_2026-11-23.md](UPSTREAM_MASTODON_PLEROMA_AUDIT_2026-11-23.md).

Current matrix:

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 281 | 15 | 253 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **679** | **77** | **1,422** |

Pleroma still has the largest number of useful adaptations (43/151, 28.5%). Fedify has the strongest rate among platforms with at least 30 reviewed commits (9/31, 29.0%), followed closely by Pleroma. Mastodon is now 15/281 (5.3%). Discourse ActivityPub is 1/3 (33.3%), but its three-commit sample is too small for a stable comparison. Gancio is 6/38 (15.8%) and Mbin is 3/14 (21.4%). Non-ActivityPub Discourse remains outside the matrix.

R274's profile action fix is in canonical FE and deployed under `uf-upstream-r274-20261129T0611Z` to social-b then social-a. Both nodes passed the 1,982-path manifest check and direct route checks; both are ready with two peers and the journal scans found zero deployment-window matches. Manifest SHA-256 is `b64dc89faeb8a5244298369115ed560379d638ee13daa0697de826f2f4b975d0`; archive SHA-256 is `c99253a38f3f1f36dcfc5168015fe67e9581aa61e05dda9e2e1cc0519ab17ecb`. No tests were run. Pleroma's 69 remaining remains arithmetic pending resolution of the twelve-row receipt gap.

## R278-R284 Mastodon review, 2026-11-29

Seven more unique Mastodon commits were dispositioned. R278 #41338's advanced multi-column feed grid, R279 #41337's Mastodon theme palette, R280 #41334's reply-status URL, R282 #41279's verified profile-field link, R283 #41330's native dialog fallback, and R284 #41328's mobile navigation spacing have no missing local equivalent. R281 #41315 only updates Ruby lockfile dependencies (`sanitize` and `crass`); local BE/FE use different sanitizer packages, so no behavior could be ported. No FE or BE source changed. Exact SHA, PR, URL, status, and disposition are in the delta TSV and the audit section above.

Current matrix:

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 288 | 15 | 246 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **686** | **77** | **1,415** |

Pleroma still has the largest number of useful adaptations (43/151, 28.5%). Fedify has the strongest rate among platforms with at least 30 reviewed commits (9/31, 29.0%), followed closely by Pleroma. Mastodon is now 15/288 (5.2%). Discourse ActivityPub is 1/3 (33.3%), but its three-commit sample is too small for a stable rate comparison. Gancio is 6/38 (15.8%) and Mbin is 3/14 (21.4%). Non-ActivityPub Discourse remains outside the matrix. Pleroma's 69 remaining is still arithmetic pending the twelve-row receipt reconciliation.

## R285 Mastodon #41674 early screen, 2026-11-29

R285 was screened from the fixed metadata after exact SHA, PR, URL, and subject receipt checks found no prior disposition. It only changes Mastodon's `i18n-tasks` configuration. Neither local project uses that tool, and the canonical FE uses React Intl, so no behavior transfers. The patch was not fetched. Counts after R285: Mastodon 534 / 289 / 15 / 245; Pleroma 220 / 151 / 43 / 69; total 2,101 / 687 / 77 / 1,414. Pleroma's remaining figure is arithmetic while its twelve-row join gap remains unresolved.
## R286 Mastodon #41678 translation batch, 2026-11-29

R286's official translation batch updates six frontend locale files and Rails locale YAML. Exact SHA, PR, URL, and subject receipt checks found no earlier disposition. Only 14 changed frontend message IDs occur in local catalogs; most refer to upstream-only UI, and the FE has no Vietnamese catalog. No translation was copied without native-language review. Counts after R286: Mastodon 534 / 290 / 15 / 244; Pleroma 220 / 151 / 43 / 69; total 2,101 / 688 / 77 / 1,413. Pleroma's remaining count remains arithmetic while the twelve-row join gap is unresolved.
## R287-R290 Mastodon review, 2026-11-29

Four unique commits were dispositioned after exact receipt checks. #41668 supplied a useful larger timestamp target, adapted in the shared FE account row. #41615 supplied a useful alert-deduplication behavior, adapted with a stable bounded toast ID. #41664's media-gallery redesign has no direct local counterpart and the local sensitive overlay already has show/hide controls. #41653 was screened early because the upstream onMedia button variant is absent locally. Counts after R290: Mastodon 534 / 294 / 17 / 240; Pleroma 220 / 151 / 43 / 69; total 2,101 / 692 / 79 / 1,409. Pleroma remaining remains arithmetic while the twelve-row receipt gap is unresolved. R287-R288 were deployed to both HA nodes under `uf-upstream-r287-r288-20261129T0707Z`; the full release receipt follows the R294 checkpoint.
## R291 Mastodon #41658 translation batch, 2026-11-29

R291's Crowdin patch had no local translation updates to adopt: Belarusian is not a supported local catalog, while the added Catalan, Basque, and Turkish message IDs are not referenced by FE source. No source change. Counts after R291: Mastodon 534 / 295 / 17 / 239; Pleroma 220 / 151 / 43 / 69; total 2,101 / 693 / 79 / 1,408. Pleroma's remaining count is arithmetic while its twelve-row join gap remains unresolved. The R287-R288 FE changes were deployed to both HA nodes under `uf-upstream-r287-r288-20261129T0707Z`.
## R292-R294 Mastodon UI review, 2026-11-29

Three unique commits were dispositioned after exact receipt checks. #41651's attached emoji picker has no local counterpart; #41652 was screened early because local icons use Tabler SVGs; #41650's scroll-padding rule has no local equivalent. Counts after R294: Mastodon 534 / 298 / 17 / 236; Pleroma 220 / 151 / 43 / 69; total 2,101 / 696 / 79 / 1,405. These remaining counts are arithmetic from the matrix totals. The 382-row Mastodon export still has a receipt join mismatch, so its raw unmatched row count is not treated as an authoritative queue. Non-ActivityPub Discourse remains excluded.

## Historical matrix and usefulness, after R294, 2026-11-29

| Project | Total commits | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 298 | 17 | 236 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **696** | **79** | **1,405** |

Pleroma has supplied the most useful adaptations by count: 43 of 151 reviewed commits (28.5%). Fedify has the highest rate among projects with at least 30 reviews: 9 of 31 (29.0%), just above Pleroma. Mastodon has 17 of 298 (5.7%). Discourse ActivityPub is 1 of 3 (33.3%), but that sample is too small for a stable rate comparison. The review totals are matrix arithmetic while the Mastodon 382-row receipt join and Pleroma twelve-row receipt join are unresolved; neither raw unmatched count is used as a queue. Discourse core outside ActivityPub remains excluded.

The full canonical FE artifact for R287-R288 was deployed social-b first, then social-a, under `uf-upstream-r287-r288-20261129T0707Z`. It has 1,982 paths / 40,546,218 bytes, manifest SHA-256 `8bc1d56d34e5a539ea2315cf487cc80f44df979feb7f7e86d559729c93a3e1f1`, and archive SHA-256 `91335676ecf7e9e7849ae98fafbccd26be1d94ec756158f123e4e7c2de067598`. Direct A, direct B, and public route/hash checks passed; both nodes are ready with two peers and both journal scans found zero deployment-window matches. Scoped rollback archives remain on both nodes. No BE restart, migration, or test run was performed.

## R295-R300 Mastodon review and FE rollout, 2026-11-29

Six unique Mastodon commits were dispositioned after exact-SHA/PR receipt checks. #41633 was omitted because it already has a PR-level review receipt; it was not fetched or counted again. R295 (#41648) is the only adaptation in this batch. R296 (#41645), R297 (#41634), R298 (#41639), R299 (#41173), and R300 (#41631) remain reviewed with no source transfer because the respective local composer, media gallery, forms, report controls, and status action states already cover or avoid the upstream issue.

### Current matrix and usefulness, after R300

Counts use Total / Reviewed / Implemented / Remaining:

| Project | Total commits | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 304 | 18 | 230 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **702** | **80** | **1,399** |

Pleroma still contributes the most useful adaptations by count (43 of 151, 28.5%). Fedify has the highest rate among projects with at least 30 reviews (9 of 31, 29.0%). Mastodon is 18 of 304 (5.9%). Discourse ActivityPub is 1 of 3, too small for a stable rate comparison. Mastodon's 382-row receipt join and Pleroma's twelve-row join remain unresolved, so the remaining counts are arithmetic, not verified queues. Discourse core outside ActivityPub remains excluded.

### R295 FE build and HA rollout

The full canonical FE source was built with Node 26.12.1, Yarn 4.18.1, and Vite 8.3.8. The immutable install completed with existing peer-dependency warnings and the production build passed. No test suite was run. The user-visible fix is recorded in FE `CHANGELOG.md`.

Release `uf-upstream-r295-r300-20261129T0812Z` contains 1,982 build-owned paths / 40,482,995 bytes. Manifest SHA-256: `e05c78647cff4baf9a5567248a0586ca1148ab6c3a6bd472cc3edbe4ba7cdb0e`; archive SHA-256: `4b084b80bb1b40086d664d116e70e35b2d90e3ddd7a0691244602cf2203fbed2`. Entry bundle: `/packs/index-DSLkMm9K.js`, SHA-256 `7f631825742dde656b1d4b8c4b2922f81004de0b1aa7795013e14190ded8433f`. Compared with the prior deployed artifact, this build has 801 newly named assets, 801 prior hashed paths no longer referenced by its manifest, and 264 changed same-path files. Each node overlaid 1,065 paths and backed up 264 changed paths; unreferenced old hashed assets were left in place.

The same artifact rolled social-b first, then social-a. Both nodes verified all 1,982 manifest paths and returned HTTP 200 for the root, index, entry bundle, lazy chunk, service worker, preferences route, and instance API. The direct route verifier also passed A, B, and public surfaces; both nodes ended ready with two peers. Each journal scan from `2026-11-29T08:13:00Z` reported `MATCH_COUNT=0`. Temporary uploads and stage trees were removed, releasing 66,843,452 bytes on each node. Rollback archive SHA-256: social-b `ac5806f099a00ebf5dc83ab2405232bd16b63a6db5e2d2d1d5777f38f1459640`; social-a `bb505ef7abf064eb999494e1934d2385209a4f52b042d054592d74f74c552b97`. No BE source change, restart, or migration was needed because the local backend already accepts a warning-only post.

## R301-R306 Mastodon review and matrix, 2026-11-29

Six unique Mastodon commits were reviewed after exact receipt checks; none was re-read from an earlier batch. R303 (#41628) is the only useful change in this batch: composer search now ignores Enter while IME input is composing. R301 (#41502) and R306 (#41600) match protections already present locally; R302 (#41608) requires a new WebAuthn feature; R304 (#40964) has no local RSS thumbnail URL bug; R305 (#41603) targets an unread bar that does not exist locally.

### Current matrix and usefulness, after R306

Counts use Total / Reviewed / Implemented / Remaining:

| Project | Total commits | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 310 | 19 | 224 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **708** | **81** | **1,393** |

Pleroma has supplied the most useful adaptations by count: 43 of 151 (28.5%). Fedify has the highest rate among projects with at least 30 reviews: 9 of 31 (29.0%). Mastodon is 19 of 310 (6.1%). Discourse ActivityPub is 1 of 3, a sample too small for a stable rate comparison. Remaining counts are arithmetic while the Mastodon and Pleroma receipt joins are unresolved. Non-ActivityPub Discourse remains excluded.

R303's full canonical FE artifact was rolled to social-b then social-a under `uf-upstream-r301-r306-20261129T0906Z-fe`. It has 1,982 paths / 40,546,686 bytes, manifest SHA-256 `21235a71957dcd5e68bfacd3b5304552dc58f08fb9a3e459a05b917078e26ba2`, archive SHA-256 `611f3f7fd2307768a1e6aeb8eafe73e10edc3fa87aeee355baba5f2f756c550b`, and entry `/packs/index-Oo_PEBAf.js` with SHA-256 `f392175431c2da41cd8bee294ee2c3735107dd91eca1bfeb66da74071b87fa53`. Direct A, B and public route checks passed; both nodes ended ready with two peers and both journal scans found zero matches. Temporary uploads/stages were removed; rollback archives remain on both nodes. No BE restart, migration or test run was performed.

## R307-R312 Mastodon review and current matrix, 2026-11-29

Six unique Mastodon commits were patch-reviewed after exact receipt checks. None yielded a source adaptation: crawler exclusions add nothing under the live robots policy; local status resizing and column truncation already handle the relevant behavior; the locale changes do not transfer cleanly; one commit changes specs only; and the removed redesign styles have no local counterpart. #41633 matched an earlier PR-level receipt and was excluded without being fetched or recounted.

### Current matrix and usefulness, after R312

Counts use Total / Reviewed / Implemented / Remaining:

| Project | Total commits | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 316 | 19 | 218 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **714** | **81** | **1,387** |

Pleroma has supplied the most implemented adaptations by count: 43 of 151 (28.5%). Fedify has the highest rate among projects with at least 30 reviews: 9 of 31 (29.0%). Mastodon is 19 of 316 (6.0%). The Discourse ActivityPub sample is 1 of 3, too small for a stable rate comparison. Remaining counts are arithmetic while the Mastodon and Pleroma receipt joins are unresolved. Non-ActivityPub Discourse is excluded.

Since R300, twelve new Mastodon commits have been reviewed (R301-R312); one produced a change (R303, the composer-search IME guard), and eleven needed no source change. The R303 FE artifact remains the latest verified release on both social nodes. The six R307-R312 dispositions are in the canonical delta TSV and audit. No build or deployment was needed for this batch.

## R313-R318 Mastodon review and current matrix, 2026-11-29

Six new Mastodon commits were reviewed after exact SHA, PR, URL, subject and prior-receipt checks. None transfers to local source: select colors are already explicit, profile unfollow is already text-labeled, one change reorganizes specs, two affect Mastodon-only automation, and the list-to-feed wording does not match the local lists feature.

### Current matrix and usefulness, after R318

Counts use Total / Reviewed / Implemented / Remaining:

| Project | Total commits | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 322 | 19 | 212 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **720** | **81** | **1,381** |

Pleroma has supplied the most implemented adaptations by count: 43 of 151 (28.5%). Fedify has the highest rate among projects with at least 30 reviews: 9 of 31 (29.0%). Mastodon is 19 of 322 (5.9%). The Discourse ActivityPub sample is 1 of 3, too small for a stable rate comparison. Remaining counts are arithmetic while the Mastodon and Pleroma receipt joins are unresolved. Non-ActivityPub Discourse is excluded.

Since R300, eighteen new Mastodon commits have been reviewed (R301-R318); one produced a change (R303, the composer-search IME guard), and seventeen needed no source change. The R303 FE artifact remains the latest verified release on both social nodes. The R313-R318 dispositions are recorded in the canonical delta TSV and audit. No build or deployment was needed for this batch.

## R319-R324 Mastodon review and current matrix, 2026-11-29

Six new Mastodon commits were dispositioned after exact receipt checks: two patch reviews and four early dependency screens. No source change transfers. The media-button work has no visible local gap; the Crowdin update removes strings still required by local features and changes a title with incompatible context; the RSpec and Ruby AWS updates target a different backend stack; and the Sass version is already newer locally.

### Current matrix and usefulness, after R324

Counts use Total / Reviewed / Implemented / Remaining:

| Project | Total commits | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 328 | 19 | 206 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **726** | **81** | **1,375** |

Pleroma has supplied the most implemented adaptations by count: 43 of 151 (28.5%). Fedify has the highest rate among projects with at least 30 reviews: 9 of 31 (29.0%). Mastodon is 19 of 328 (5.8%). The Discourse ActivityPub sample is 1 of 3, too small for a stable rate comparison. Remaining counts are arithmetic while the Mastodon and Pleroma receipt joins are unresolved. Non-ActivityPub Discourse is excluded.

Since R300, twenty-four new Mastodon commits have been dispositioned (R301-R324); one produced a change (R303, the composer-search IME guard), and twenty-three needed no source change. Six of those dispositions (R319-R324) comprise two detailed patch reviews and four metadata/dependency screens. The R303 FE artifact remains the latest verified release on both social nodes. No build or deployment was needed for R319-R324.

## R325-R330 Mastodon commit review and rollout checkpoint, 2026-11-29

The six candidates were checked by exact SHA, PR, URL, and subject before review; none had a prior receipt. Three patches received detailed review and three were screened by their changed workflow, frontend, or documentation paths. None maps to missing local behavior, so no code change, build, or deployment was needed. The existing approved full FE artifact remains deployed and was checked read-only on social-a, social-b, and the public site.

Pleroma still leads by number of implemented adaptations: 43 of 151 reviewed (28.5%). Fedify has the highest implementation rate among projects with at least 30 reviewed commits: 9 of 31 (29.0%). Mastodon is 19 of 334 (5.7%). The three ActivityPub Discourse commits remain 3 reviewed / 1 implemented; they were not reopened. Non-ActivityPub Discourse remains out of scope.

The prior audit identifies four redundant historical rereads: Mastodon SHA 2c32e501 and Pleroma PRs #8054, #8049, and #8004. They are not fresh review coverage. It also records that the three ActivityPub Discourse commits were not reread. The R325-R330 SHA/PR/URL/subject preflight found no earlier receipt for this batch.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 334 | 19 | 200 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **732** | **81** | **1,369** |

The remaining Pleroma count is still arithmetic, not a verified queue, until its twelve-row join gap is resolved. Mastodon also retains an unresolved source-window join. The latest upstream branch tips match the saved window: Mastodon main b883ea22f980049fbcde03bd4e4e82a7bc22470f and Pleroma develop aea24a97c41525780e3911ea219b7d2851f5062f.

## R331-R336 Mastodon interaction-count preference and commit dispositions, 2026-11-29

Six new Mastodon commits were checked against exact SHA, PR, URL, subject, and prior-receipt records. No earlier receipt matched this batch and no commit was reopened. R331 is the only source adaptation. R332-R336 were screened against canonical FE/BE behavior and dependencies; none required a source change.

- R331, #41561: add a preference to hide interaction counts in feeds. Implemented in the canonical FE as `home.shows.interactionStats`, defaulting to true. The preference view exposes the toggle; when disabled, the shared status action bar receives zero reply, repost, and like counts. The existing Pleroma `pleroma_settings_store` persists the user setting, so no BE runtime change or migration is needed.
- R332, #41601: temporarily dismiss a language hint. The local compose flow has no analogous language hint or dismissal state.
- R333, #41602: update the digest pin for Mastodon's Crowdin action. No matching local Crowdin workflow exists.
- R334, #41532: move a relationships controller spec into a system/request spec. This changes test organization only.
- R335, #41562: update `@reduxjs/toolkit` to 2.14.0. The canonical FE already declares `^2.14.0`.
- R336, #41554: combine examples in an `AP::ProcessAccountService` spec. This is test-only.

A substring check for `41532` initially matched inside an unrelated Bonfire hash; exact SHA, PR, URL, and subject checks confirmed that R334 was not previously reviewed. The four older redundant rereads recorded in the audit history remain the only known duplicates.

Counts after R336:

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 340 | 20 | 194 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **738** | **82** | **1,363** |

Pleroma still contributes the most implementations by count (43/151); Fedify has the highest implementation rate among projects with at least 30 reviewed commits (9/31). Mastodon is 20/340 after this batch's single implementation. Remaining Mastodon and Pleroma values are arithmetic while their 382-row and 12-row receipt joins remain unresolved. Non-ActivityPub Discourse is excluded.

The canonical FE build `uf-upstream-r331-r336-20261129T1117Z-fe` was deployed to both social nodes, social-b first then social-a. Artifact SHA-256 is `47f7ad6e7e34a27d99a6fcb8d47dad3fe0460e862aa1cd74c369d36db3f65628`; manifest SHA-256 is `4e8820d38b38dfa514e116fed283742f3ffe3dd21524bc9e722c618e22b41ef1`. The overlay wrote 1,069 paths (804 new and 265 replacements), retained 803 old content-hashed paths, and skipped all `instance/` configuration. A scoped 265-file rollback archive remains on each node. Direct A, direct B, and public root, preferences, entry bundle, split JS chunk, CSS, service worker, manifest, and `/api/v2/instance` checks returned HTTP 200. Both nodes are undrained and ready with two peers. No Pleroma service restart or BE migration was performed.

## R337-R343 Mastodon review and current usefulness matrix, 2026-11-29

Seven unique Mastodon commits passed exact SHA, PR, URL, subject, and receipt checks. R337 #41346 is the only useful change: the canonical FE now hides the report Deactivate action for remote, unapproved, or already disabled targets because the BE ignores remote disable requests. R338 #41573 and R339 #41574 add Mastodon-specific button animations. R340 #41576 animates counters, while the local action bar uses compact localized counts. R341 #41571 addresses a reload path already prevented by both the form wrapper and submit handler. R342 #41599 restores a mute action already available locally. R343 #41580 fixes IME handling already guarded by the local spoiler and autosuggest inputs. No commit in this batch was previously dispositioned.

Pleroma continues to provide the most useful adaptations by count (43 of 151, 28.5%). Fedify has the highest implementation share among projects with at least 30 reviewed commits (9 of 31, 29.0%); Pleroma is close at 28.5%. Mastodon is now 21 of 347 (6.1%). Discourse ActivityPub is 1 of 3, too small for a stable rate comparison. Gancio is 6 of 38 (15.8%) and Mbin is 3 of 14 (21.4%). The cumulative Reviewed column is the existing disposition count and includes earlier metadata screens; all seven commits in this batch received patch-level review.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 347 | 21 | 187 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **745** | **83** | **1,356** |

Mastodon and Pleroma remaining counts are arithmetic, not verified unique queues, while the 382-row Mastodon source-window and 12-row Pleroma receipt joins remain unresolved. Non-ActivityPub Discourse remains excluded.

## R344-R346 Mastodon review and usefulness matrix, 2026-11-29

Three unique Mastodon commits passed exact SHA, PR, URL, subject, and prior-receipt checks and received patch-level review. None produced a source change. The column-border commit targets Mastodon's persistent multi-column layout; the LoadGap border change has no local counterpart because the local button has no border; the gallery change moves Mastodon's content-warning blur class, while the local status uses a separate overlay and gallery sizing rules. No local defect was evidenced.

Pleroma still has the most implemented adaptations by count: 43 of 151 reviewed (28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews: 9 of 31 (29.0%). Mastodon is 21 of 350 (6.0%). Discourse ActivityPub remains 1 of 3, too small for a stable rate comparison. Non-ActivityPub Discourse remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 350 | 21 | 184 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **748** | **83** | **1,353** |

The Mastodon and Pleroma remaining values are arithmetic, not verified unique queues, until their receipt joins are reconciled. No build or deployment was needed because this batch changed no source.

## R347-R355 Mastodon review and usefulness matrix, 2026-11-29

Nine unique Mastodon commits passed exact SHA, PR, URL, subject, and prior-receipt checks. All nine received patch-level review. R350 was adapted to the local modal history handler; the other eight had no missing behavior to port.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 359 | 22 | 175 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **757** | **84** | **1,344** |

Pleroma has supplied the largest number of implemented adaptations: 43 of 151 reviewed (28.5%). Fedify has the highest rate among projects with at least 30 reviews: 9 of 31 (29.0%); Pleroma is close at 28.5%. Mastodon is 22 of 359 (6.1%). Discourse ActivityPub is 1 of 3, too small for a stable rate comparison.

Remaining counts are arithmetic rather than verified unique queues while the 382-row Mastodon and 12-row Pleroma receipt joins are unresolved. Non-ActivityPub Discourse is excluded.

## R356-R359 Mastodon review and usefulness matrix, 2026-11-29

Four unique Mastodon commits passed exact SHA, PR, URL, subject, and prior-receipt checks. None required a source change. The mobile-back proposal overlaps the existing modal history path; its nav and sheet surfaces have no local equivalent.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 363 | 22 | 171 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **761** | **84** | **1,340** |

Pleroma still supplies the most implemented adaptations by count (43/151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviewed commits (9/31, 29.0%). Mastodon is 22/363 (6.1%). Discourse ActivityPub is 1/3, too small for a stable comparison.

Remaining values are arithmetic rather than verified unique queues while the Mastodon and Pleroma receipt joins are unresolved. Non-ActivityPub Discourse remains excluded.

## R360-R363 Mastodon review and usefulness matrix, 2026-11-29

Four new commits received patch-level review; one yielded two locale corrections and the other three had no applicable local behavior. The R295 PR-only receipt miss for #41633 was found before counting this batch and is recorded as an excluded duplicate in the audit. Future patch retrieval is gated on both PR and full-SHA receipt matching.

Pleroma continues to provide the most implemented adaptations by count (43 of 151 reviewed, 28.5%). Fedify has the highest rate among projects with at least 30 reviews (9 of 31, 29.0%). Mastodon is 23 of 367 (6.3%). Discourse ActivityPub is 1 of 3 and too small for a stable rate comparison. Non-ActivityPub Discourse is excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 367 | 23 | 167 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **765** | **85** | **1,336** |

Mastodon and Pleroma remaining values are arithmetic rather than verified unique queues while the 382-row Mastodon and 12-row Pleroma receipt joins remain unresolved.
## R364-R370 Mastodon usefulness checkpoint, 2026-11-29

Seven unique dependency and workflow commits were patch-reviewed. No change applied: local Vite and Sass were already newer; the remaining dependencies or GitHub workflows were absent or owned by Mastodon's separate streaming service. Mastodon remains 23 of 374 reviewed (6.1%); Pleroma remains the largest contributor by implementation count (43 of 151, 28.5%), while Fedify has the highest rate among projects with at least 30 reviews (9 of 31, 29.0%).

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 374 | 23 | 160 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **772** | **85** | **1,329** |

Remaining Mastodon and Pleroma counts are arithmetic until the 382-row Mastodon and 12-row Pleroma receipt joins are reconciled. Non-ActivityPub Discourse remains excluded. No build or deployment was needed.
## R371-R378 Mastodon review and Pleroma receipt screen, 2026-11-29

Eight unique Mastodon commits were dispositioned. None transferred behavior. The Pleroma QtFastStart branch rows were mapped to the already-reviewed #8065 PR and were not reopened, so Pleroma counts do not change. The earlier review declined the unbounded in-memory upload parser; the local parser remains confined to media-preview processing.

Pleroma remains the largest contributor by implementation count (43 of 151, 28.5%). Fedify has the highest rate among projects with at least 30 reviews (9 of 31, 29.0%). Mastodon is 23 of 382 (6.0%). Non-ActivityPub Discourse remains excluded.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 382 | 23 | 152 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **780** | **85** | **1,321** |

The remaining counts are arithmetic until the 382-row Mastodon and 12-row Pleroma receipt joins are reconciled. No build or deployment was needed.

## R379-R386 Mastodon review and useful returns, 2026-11-29

Eight unique Mastodon commits were dispositioned. One of eight produced a useful FE adaptation: translated the mute-duration label in five locales. Pleroma had no new commits reviewed in this batch.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 390 | 24 | 144 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **788** | **86** | **1,313** |

Pleroma still contributes the most implemented adaptations by count (43 of 151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews (9 of 31, 29.0%). Mastodon is 24 of 390 (6.2%). These accumulated counts measure prior dispositions; they do not imply that every reviewed commit had equal value.

Remaining Mastodon and Pleroma counts are arithmetic until their 382-row and 12-row receipt joins are reconciled, so they are not verified unique queues. Non-ActivityPub Discourse is excluded.

## R387-R394 Mastodon review and usefulness update, 2026-11-29

Eight unique Mastodon commits were dispositioned, with zero new adaptations. The crawler-controls proposal was recorded without changing server policy: local robots.txt is generated from the configured indexable flag, while the upstream commit adds a persisted admin override and changes crawler directives.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 398 | 24 | 136 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **796** | **86** | **1,305** |

Pleroma still has the most implemented adaptations by count (43 of 151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews (9 of 31, 29.0%). Mastodon is 24 of 398 (6.0%). This batch added no implemented changes. Non-ActivityPub Discourse is excluded.

Mastodon and Pleroma remaining counts are arithmetic pending reconciliation of the 382-row Mastodon and 217-row Pleroma source inventory against exact SHA and PR receipts. The source window is not the same as the matrix totals, so it is not treated as a verified remaining queue.


## Current-head receipt reconciliation, 2026-11-29

The verified Mastodon interval from #41794 (`9bd703117f9945f9a3ac657ba045e2549898bfcc`) through #41954 (`b883ea22f980049fbcde03bd4e4e82a7bc22470f`) contains 136 commits. All have existing exact-SHA dispositions: 55 are in the current delta TSV and 81 are in older commit-level audit/matrix receipts. Pleroma's three commits from saved head `8b548c7cb0006b3151b4a18b8b0d8696a2bcf6d6` through `aea24a97c41525780e3911ea219b7d2851f5062f` already have R266-R268 dispositions.

A prior 21-commit no-receipt candidate list was a false positive caused by omitting older audit/matrix records from the join. Those commits were not re-reviewed or counted again. No source changes, build, or deployment resulted. Matrix counts remain unchanged; Mastodon and Pleroma remaining figures are arithmetic pending the source-inventory receipt join.


## R395 Mastodon review and usefulness update, 2026-11-29

Mastodon #41514 removes a three-line `.watchmanconfig` file. The canonical BE and FE have no corresponding root configuration, so it was screened with no transfer. No source change, test, build, or deployment was needed.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 399 | 24 | 135 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **797** | **86** | **1,304** |

Pleroma still has the highest implementation count (43 of 151, 28.5%). Fedify has the highest rate among projects with at least 30 reviews (9 of 31, 29.0%). Mastodon is 24 of 399 (6.0%). The remaining Mastodon and Pleroma figures are arithmetic, not verified unique queues, until exact SHA and PR joins against the pinned source inventory are complete. Non-ActivityPub Discourse is excluded.

## R396-R403 Mastodon review and usefulness update, 2026-11-29

Two of eight newly reviewed Mastodon commits transferred useful behavior: R396 clears search on Escape after suggestions are dismissed, and R400 lets long vertically written Mongolian posts scroll horizontally. Six commits had no local equivalent or applicable behavior. Pleroma had no new commit in this batch. The FE adaptations are in canonical source; production build and rollout are pending.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 407 | 26 | 127 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **805** | **88** | **1,296** |

Pleroma still leads by implementation count (43/151, 28.5%). Fedify has the highest rate among projects with at least 30 reviewed (9/31, 29.0%). Mastodon is 26/407 (6.4%). Mastodon and Pleroma remaining values are arithmetic while their source-inventory receipt join remains open. Non-ActivityPub Discourse is excluded.
## R396-R403 FE rollout closeout, 2026-11-29

The two useful Mastodon adaptations are now running on social-b and social-a from the same full canonical FE artifact, uf-upstream-r396-r403-20261129T1807Z-fe. Both nodes are ready with two cluster members and passed direct route and asset-hash checks; the public FE route checks passed. No backend restart or migration occurred. Detailed hashes, rollback archives, and journal counts are in the release receipt under .codex-deploy.

Counts remain: Mastodon 534 / 407 / 26 / 127; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 805 / 88 / 1,296. Non-ActivityPub Discourse is excluded. Mastodon and Pleroma remaining figures are arithmetic until the pinned source-inventory receipt join is complete.

## Mastodon R404-R420 review and matrix update, 2026-11-29

This batch dispositioned 17 unique Mastodon commits. Thirteen were metadata/path screens and four received patch-level review. No new behavior transferred. The simple Pleroma source-join no-hit list was corrected to include branch-to-PR ancestry; PR-hit-check-context still needs receipt context and does not settle the remaining count. One duplicate reread occurred for Pleroma #8051 before its existing receipt was found; it caused no source edit or count.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 424 | 26 | 110 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **822** | **88** | **1,279** |

The recorded remaining values for Mastodon and Pleroma are arithmetic, not verified unique queue sizes. Non-ActivityPub Discourse remains excluded. Pleroma leads implementation count (43 of 151, 28.5%); Fedify leads implementation rate among projects with at least 30 reviews (9 of 31, 29.0%). This batch contributes no new implementation, so usefulness rankings are unchanged. The two useful FE behaviors from R396 and R400 remain the latest new adaptations and are already running on social-b and social-a.

## Live FE verification, 2026-11-29T19:10:21Z

Read-only direct checks at social-a (192.168.250.41:4000) and social-b (192.168.250.68:4000) returned /readyz HTTP 200 with ready=true, two connected nodes, replicated media ok, database ok, and version 3.9.0+unfathomably-be. On both nodes, /index.html, /sw.js, the entry bundle, the About chunk, and boot CSS returned HTTP 200 and matched the R396-R403 artifact hashes: index 99483a4f20c28eb1be80baf956534629570ed98d17bf58e9f7d0f906c4939ee5; service worker 2388c6594120881bcc320b9b2a5033515abb1339a19579ff1776bba333344fff; entry 0e98eafbd05020543d15b07e5ec006188b742941a23d842470d245a3e6619a2f; About 4bb21f7287eeccd6c0b608faabda2a0623115dec71750fce9b92a27012a88f2c; boot CSS 16c2ab9028931a87e724ac8e5ecba7e9363fcf7aa9ea0783cf051af1507e2fdf. No live state changed.


## Mastodon R421-R425 review and usefulness update, 2026-11-29

Five previously unreceipted Mastodon commits received patch-level review. Two transferred useful FE behavior: the search shortcut now reaches a visible search field on small screens, and taps on the clear-search icon reach its button in Safari. Three patches had no local transfer. Pleroma had no new disposition in this batch.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 429 | 28 | 105 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **827** | **90** | **1,274** |

Pleroma has the highest implementation count (43/151, 28.5%). Fedify has the highest rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 28/429 (6.5%). The two useful Mastodon adaptations are now live on social-a and social-b from full canonical FE artifact uf-upstream-r421-r425-20261129T1947Z-fe; see the rollout closeout below. Remaining Mastodon and Pleroma counts are arithmetic, not verified unique queue sizes. Non-ActivityPub Discourse remains excluded.

## R421-R425 FE rollout closeout, 2026-11-29

The full canonical FE artifact uf-upstream-r421-r425-20261129T1947Z-fe was deployed social-b first, then social-a. Both nodes are ready, undrained, cluster-connected, and serve matching hashes for the index, service worker, entry bundle, About chunk, and boot CSS. Public route and asset verification passed; both post-deployment journal scans had zero relevant matches and zero error-priority entries. Temporary upload/staging paths were removed, and the two 88-file rollback archives remain. No BE runtime source, restart, or migration was part of this rollout. Details are in .codex-deploy/uf-upstream-r421-r425-20261129T1947Z-fe/release-receipt.json.

Counts remain after R425: Mastodon 534 / 429 / 28 / 105; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 827 / 90 / 1,274. Non-ActivityPub Discourse remains excluded. Remaining Mastodon and Pleroma values are arithmetic, not verified unique queue sizes.


## Mastodon R426 screen and matrix update, 2026-11-29

R426 is a security change to Mastodon's email sign-in-token flow. The local BE has no corresponding email challenge; its separate TOTP MFA flow already has short-lived persisted challenges, challenge/verify rate limits, and account-status checks. No source implementation transferred.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 430 | 28 | 104 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **828** | **90** | **1,273** |

Pleroma still leads by implementation count (43/151, 28.5%). Fedify has the highest rate among projects with at least 30 reviewed (9/31, 29.0%); Mastodon is 28/430 (6.5%). Mastodon and Pleroma remaining values are arithmetic, not verified unique queue sizes. Non-ActivityPub Discourse remains excluded.


## Mastodon R427-R431 review and matrix update, 2026-11-29

Five more unique Mastodon commits were screened. The Ruby workflow, locale catalog, Renovate rule, and Bundler changes have no direct safe transfer; the FormatJS update targets an older major version than canonical FE. No source implementation was added.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 435 | 28 | 99 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **833** | **90** | **1,268** |

Pleroma remains highest by implementation count (43/151, 28.5%); Fedify remains highest by rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 28/435 (6.4%). Mastodon and Pleroma remaining values are arithmetic. Non-ActivityPub Discourse remains excluded.


## Mastodon R432-R436 review and matrix update, 2026-11-29

Five unique Mastodon commits were screened. Ruby-only lint and annotation packages, an unused Axios dependency, an already-matched react-redux version, and a Chromaui action pin do not transfer to the canonical repositories. No implementation was added.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 440 | 28 | 94 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **838** | **90** | **1,263** |

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify leads by rate among projects with at least 30 reviews (9/31, 29.0%). Mastodon is 28/440 (6.4%). Mastodon and Pleroma remaining values are arithmetic. Non-ActivityPub Discourse remains excluded.


## Mastodon R437-R441 review and matrix update, 2026-11-29

Five unique Mastodon commits covered Ruby dependencies, CI images, the Node version used by Mastodon's workflow, and a Rails pagination library. None maps to the canonical dependency graphs or deployment workflow. No implementation was added.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 445 | 28 | 89 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **843** | **90** | **1,258** |

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify remains highest by rate among projects with at least 30 reviews (9/31, 29.0%). Mastodon is 28/445 (6.3%). Mastodon and Pleroma remaining counts are arithmetic; non-ActivityPub Discourse remains excluded.


## Mastodon R442-R446 review and matrix update, 2026-11-29

Five unique Mastodon commits were screened: Ruby S3 library, older Sass version, absent PostCSS package, locale catalog updates without shared source keys, and an unrelated LibreTranslate image tag. No safe local change transferred.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 450 | 28 | 84 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **848** | **90** | **1,253** |

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify leads by rate among projects with at least 30 reviews (9/31, 29.0%). Mastodon is 28/450 (6.2%). Mastodon and Pleroma remaining counts are arithmetic; non-ActivityPub Discourse remains excluded.


## Mastodon R447-R449 review and matrix update, 2026-11-29

Three unique commits update Ruby gems or Mastodon's Renovate container rules. None maps to the canonical dependency or update configuration. No implementation was added.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 453 | 28 | 81 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **851** | **90** | **1,250** |

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify leads by rate among projects with at least 30 reviews (9/31, 29.0%). Mastodon is 28/453 (6.2%). Mastodon and Pleroma remaining counts are arithmetic; non-ActivityPub Discourse remains excluded.


## Mastodon R450-R455 review and matrix update, 2026-11-29

Six unique Mastodon commits were reviewed. One composer sensitivity correction transferred to canonical FE. The other five either have no matching moderation or locale feature, or the local quote-media and virtual-thread views already cover the reported behavior.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 459 | 29 | 75 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **857** | **91** | **1,244** |

By implemented volume, Pleroma supplied the most adopted changes (43), followed by Mastodon (29) and Fedify (9). Among projects with at least 30 reviews, Fedify has the highest implementation rate at 9/31 (29.0%), narrowly ahead of Pleroma at 43/151 (28.5%). Gancio is 6/38 (15.8%), and Mastodon is 29/459 (6.3%). Mbin is 3/14 (21.4%); the ActivityPub Discourse row is 1/3, both small cohorts. Bonfire, BookWyrm, NodeBB, and Pixelfed have no implemented changes in this matrix. Non-ActivityPub Discourse remains excluded.

The R450-R455 batch had no duplicate reviews. The campaign's earlier five acknowledged duplicate rereads remain unchanged.

## Mastodon R456-R464 review and matrix update, 2026-11-29

Nine unique Mastodon commits were reviewed. The Shift+Tab autosuggest behavior transferred to canonical FE; eight commits had no additional transferable change.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 468 | 30 | 66 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **866** | **92** | **1,235** |

Pleroma has supplied the most implemented changes by count (43/151, 28.5%). Among projects with at least 30 reviews, Fedify has the highest implementation rate (9/31, 29.0%), just ahead of Pleroma. Gancio is 6/38 (15.8%) and Mastodon is 30/468 (6.4%). Mbin is 3/14 (21.4%); Discourse ActivityPub is 1/3 and remains a small cohort. Bonfire, BookWyrm, NodeBB, and Pixelfed have no implementations in this matrix. Non-ActivityPub Discourse remains excluded.

The R456-R464 batch added one FE implementation and no BE runtime change. A previously receipted Pleroma #8021 was accidentally retrieved during screening; it was not counted or added again. The cumulative acknowledged accidental duplicate reread count is six.
## Mastodon R465-R470 review and matrix update, 2026-11-29

Six unique Mastodon commits were reviewed. They cover Ruby dependencies, build tooling, a runner label, familiar-follower translation values, and developer timing instrumentation. None maps to a missing local behavior or dependency, so no source change was added.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 474 | 30 | 60 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **872** | **92** | **1,229** |

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews (9/31, 29.0%). Gancio is 6/38 (15.8%), and Mastodon is 30/474 (6.3%). Mbin is 3/14 (21.4%); Discourse ActivityPub is 1/3 and remains a small cohort. Non-ActivityPub Discourse remains excluded.

No duplicates were rereviewed or credited in R465-R470. Pleroma counts are unchanged; no new Pleroma row was added.
## Mastodon R471-R476 review and matrix update, 2026-11-29

Six unique Mastodon commits were reviewed. R471 is Ruby dependency-only, R472 is release metadata that records the identifier-verification advisory, R473-R474 match existing local actor/key and redirect containment, and R475 is a Mastodon-specific restyle. R476 exposed a native-button keydown issue in the local picker; its adapted fix is in canonical FE and is built for HA deployment.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 480 | 31 | 54 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **878** | **93** | **1,223** |

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify has the highest rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 31/480 (6.5%). Remaining counts are arithmetic. The Mastodon source export has 382 rows and its historical receipt join is not one-to-one, so unmatched rows are not treated as the remaining queue. Non-ActivityPub Discourse remains excluded.

The canonical FE change passed the TypeScript check and production build; tests were not run. No BE runtime source changed. Deployment and direct node verification are recorded in the R471-R476 review receipt.
## Mastodon R477-R482 review and matrix update, 2026-11-29

Six unique Mastodon commits were reviewed. Five are Mastodon-specific Ruby, Rails, or CI changes. R480's Vitest update maps to the FE toolchain and was adapted to the local 5.1.0 lockfile; no production runtime change resulted. Pleroma's current head is already recorded as R268, and its receipt join contains no unreceipted SHA rows for this window.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 486 | 32 | 48 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **884** | **94** | **1,217** |

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 32/486 (6.6%). Remaining counts are arithmetic. The Mastodon source export has 382 rows and is not a one-to-one historical receipt join; it is not used as the remaining denominator. Non-ActivityPub Discourse remains excluded.

The Vitest lock update passed the canonical FE TypeScript check. Tests and production build were not run for the tooling-only change. No BE runtime source changed and no production deployment was required.
## Mastodon R483-R488 review and matrix update, 2026-11-29

Six unique Mastodon commits were reviewed. Only R488 transferred: the local FE already uses eslint-plugin-jsdoc, and its lock was updated to 65.5.2 under the existing age gate. Five commits had no matching local Ruby package, PostCSS dependency, or translatable source string. Pleroma remains at R268 with no new unreceipted SHA in the current inventory join.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 492 | 33 | 42 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **890** | **95** | **1,211** |

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 33/492 (6.7%). Remaining counts are arithmetic. The Mastodon source export has 382 rows and is not a one-to-one historical receipt join; it is not used as the remaining denominator. Non-ActivityPub Discourse remains excluded.

The FE TypeScript check passed after the dev-tooling update. Tests and production build were not run; the runtime bundle was unchanged, so no production deployment was needed. No BE runtime source changed.
## Mastodon R489-R494 review and matrix update, 2026-11-29

Six unique Mastodon commits were reviewed; none transfers. R489-R490 have no matching FE dependency, R491 targets absent Mastodon stylesheet owners, R492 changes the FFmpeg image architecture, R493 has no local admin contact-card behavior, and R494 is Ruby-only. Pleroma remains at R268 with no new unreceipted SHA in the current inventory join.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 498 | 33 | 36 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **896** | **95** | **1,205** |

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 33/498 (6.6%). Remaining counts are arithmetic. The Mastodon source export has 382 rows and is not a one-to-one historical receipt join; it is not used as the remaining denominator. Non-ActivityPub Discourse remains excluded.

No BE or FE runtime source changed. No tests, build, or production deployment were needed.
## Mastodon R495-R500 review and matrix update, 2026-11-30

Six unique Mastodon commits were reviewed. Only R496 transfers: the local FE uses type-fest PartialDeep in its fixture factory and now resolves the age-qualified v6.0.3 release. The other five commits have no matching settings branch, dependency, Ruby workflow, or Mastodon composer DOM in the canonical repositories. Pleroma remains at R268 with no new unreceipted SHA in the current inventory join.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 504 | 34 | 30 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **902** | **96** | **1,199** |

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 34/504 (6.7%). Remaining counts are arithmetic. The Mastodon source export has 382 rows and is not a one-to-one historical receipt join; it is not used as the remaining denominator. Non-ActivityPub Discourse remains excluded.

The FE TypeScript check passed after the dev-tooling update. Tests and production build were not run; the runtime bundle was unchanged, so no production deployment was needed. No BE runtime source changed.
## Upstream matrix reconciliation and Terser implementation, 2026-11-30

The six commits selected after the R500 cursor were already covered by this matrix's November 24 review batch and Mastodon interval review. The initial duplicate check examined the audit and delta but missed this matrix, so six existing patches were re-read. This continuation credits zero new reviews and adds no duplicate delta rows.

The previously deferred Terser update (#41842, SHA ffbb3e4e964feb1f05f26638c79639197fac0710) is now implemented in canonical FE. The current dependency chain is workbox-build -> @rollup/plugin-terser -> terser, and the FE uses vite-plugin-pwa with injectManifest. The lock now resolves age-qualified Terser 5.51.4. The immutable install and production build passed; the same artifact was deployed to social-b and social-a. The service worker output hash matches the previous artifact, so no output change is attributed specifically to Terser. The other five commits remain previously screened as no-transfer.

Counts after this implementation (Total / Reviewed / Implemented / Remaining): Mastodon 534 / 504 / 35 / 30; Pleroma 220 / 151 / 43 / 69; total in scope 2,101 / 902 / 97 / 1,199. Review counts and remaining counts did not change; one previously reviewed implementation was completed. Non-ActivityPub Discourse remains excluded.

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 35/504 (6.9%).
## Mastodon R507-R512 review and matrix update, 2026-11-30

Six previously unreceipted Mastodon candidates were screened after exact SHA and PR checks against the audit, delta, matrix, and source-inventory receipt join. R507-R511 only update GitHub Actions files, which neither canonical repository owns, so those patches were dropped before retrieval. R512's advanced-column composer padding has no local match because the canonical FE opens its composer in a modal and reserves mobile navigation space in the shared layout. No transfer. Pleroma is unchanged.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 510 | 35 | 24 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **908** | **97** | **1,193** |

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 35/510 (6.9%). Remaining counts are arithmetic. The Mastodon Git range inventory discrepancy remains open (518 reconstructed commits versus 534 in the saved matrix), so the saved matrix denominator is retained. Non-ActivityPub Discourse remains excluded.

No source changed, so no build, test, or production deployment was needed. Five workflow-only candidates were screened by path without retrieving their patches.
## Mastodon R513-R518 review and matrix update, 2026-11-30

Six previously unreceipted Mastodon commits were reviewed. R513's seven changed FE locale keys have no exact canonical English-source match; its server locale changes are Rails-specific. R514 and R515 consolidate Mastodon's own redesigned composer and button systems, which do not match the canonical FE's Lexical modal composer or Tailwind controls. R516 targets Mastodon Sass rules, R517's flush-tile rounding does not match the local 2px gallery gutters, and R518's TypeScript conversion is already present. No transfer. Pleroma is unchanged.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 516 | 35 | 18 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **914** | **97** | **1,187** |

Pleroma remains highest by implemented count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 35/516 (6.8%). Remaining counts are arithmetic. The Mastodon Git range inventory discrepancy remains open (518 reconstructed commits versus 534 in the saved matrix), so the saved matrix denominator is retained. Non-ActivityPub Discourse remains excluded.

No source changed, so no build, test, or production deployment was needed.

## Mastodon R519-R524 review and matrix update, 2026-11-30

Six previously unreceipted Mastodon commits were reviewed. R519's reply connector is already full-row in canonical FE. R520 has no shippable Belarusian locale match. R521 targets a textarea focus contract not present in the Lexical composer. R522's Sass color/column selectors have no Tailwind equivalent. R523's disabled action state was adapted to the canonical status button. R524 changes only a Mastodon GitHub Actions Ruby matrix and was dropped before patch retrieval. Pleroma had no new unreceipted candidate in this inventory window.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 522 | 36 | 12 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **920** | **98** | **1,181** |

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 36/522 (6.9%). The highest useful transfer in this batch came from Mastodon; project-wide, Pleroma still has the largest number of adopted changes. The Mastodon Git range discrepancy remains open (518 reconstructed commits versus 534 in the saved matrix), so the saved matrix denominator is retained. Non-ActivityPub Discourse remains excluded.

Canonical FE TypeScript checking and production build passed; tests were not run. The FE change was deployed from one artifact to social-b then social-a and verified directly and through the public site. No BE runtime source changed.

## Mastodon R519-R524 review and matrix update, 2026-11-30

Six previously unreceipted Mastodon commits were reviewed. R519's reply connector is already full-row in canonical FE. R520 has no shippable Belarusian locale match. R521 targets a textarea focus contract not present in the Lexical composer. R522's Sass color/column selectors have no Tailwind equivalent. R523's disabled action state was adapted to the canonical status button. R524 changes only a Mastodon GitHub Actions Ruby matrix and was dropped before patch retrieval. Pleroma had no new unreceipted candidate in this inventory window.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 522 | 36 | 12 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **920** | **98** | **1,181** |

Pleroma remains highest by implementation count (43/151, 28.5%). Fedify remains highest by implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 36/522 (6.9%). The highest useful transfer in this batch came from Mastodon; project-wide, Pleroma still has the largest number of adopted changes. The Mastodon Git range discrepancy remains open (518 reconstructed commits versus 534 in the saved matrix), so the saved matrix denominator is retained. Non-ActivityPub Discourse remains excluded.

Canonical FE TypeScript checking and production build passed; tests were not run. The FE change was deployed from one artifact to social-b then social-a and verified directly and through the public site. No BE runtime source changed.


## Mastodon R525-R530 review and matrix update, 2026-11-30

R525's composer update exposed that warning text alone passed canonical FE's empty-post check. The adapted guard now requires body text, media, a poll, or a quote; local optional-warning wording, draft visibility, and combined character accounting remain. R526 is already superseded by the local patched dependency version. R527 has no standalone composer owner here; R528 is formatting-only; R529's unused value is absent locally; R530 changes Storybook files with no canonical FE counterpart. Pleroma had no newly unreceipted candidates in the current inventory join.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 528 | 37 | 6 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **926** | **99** | **1,175** |

Pleroma has the most adopted changes (43/151, 28.5%). Fedify has the highest implementation rate among projects with at least 30 reviews (9/31, 29.0%); Mastodon is 37/528 (7.0%). The useful transfer in this batch came from Mastodon (1/6). The Mastodon range discrepancy remains open (518 reconstructed commits versus 534 in the saved matrix), so the saved denominator remains in use. Non-ActivityPub Discourse remains excluded.


Canonical FE type checking and production build passed; tests were not run. The complete artifact uf-upstream-r525-r530-20261130T0222Z-fe was deployed to social-b then social-a. Both nodes ended ready and undrained with two cluster members; direct route/API checks and public route/hash checks passed. Each rollback archive contains 88 files and was retained. Release staging was removed. Journal review found one outbound featured-collection fetch returning HTTP 500 from wolfgirl.bar on social-b, with zero local HTTP 500, static-file, or controller errors. The observed /readyz 503 responses were during the intentional drains and recovered before traffic was restored. No BE runtime source changed.


## Mastodon R531-R536 review and matrix update, 2026-11-30

R531's Inter font-weight change has no matching local font owner. R532's PropTypes lint preparation has no local PropTypes surface. R533 adds WebAuthn specs, with no local WebAuthn subsystem; it was dropped before patch retrieval. R534 changes Rails terms/privacy serializers that do not exist in the Elixir BE. R535 exposed a useful media-disclosure gap and is adapted in canonical FE. R536 updates the Mastodon Custom Feed editor, which has no local counterpart. Only R534 and R535 patches were fetched; no commit was re-read. Pleroma's pinned head is unchanged. The R5 join contains zero no-receipt-hit rows, but the 69 Pleroma arithmetic remainder remains unreconciled.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 151 | 43 | 69 |
| **Total in scope** | **2,101** | **932** | **100** | **1,169** |

Pleroma remains highest by implementation count (43/151, 28.5%); Fedify leads by implementation rate among projects with at least 30 reviews (9/31, 29.0%). Mastodon is 38/534 (7.1%). The Mastodon denominator discrepancy remains open (518 reconstructed first-parent commits versus 534 in the saved matrix). Remaining counts are arithmetic. Non-ActivityPub Discourse remains excluded.

Canonical FE locale checks, TypeScript checking, and production build passed; tests were not run. Full FE artifact uf-upstream-r531-r536-20261130T0307Z-fe was deployed social-b then social-a and passed direct and public route/hash verification. Both nodes ended ready, undrained, and connected to two cluster members. Temporary staging was removed; scoped rollback archives were retained. No BE runtime source changed.

## Pleroma receipt reconciliation and R159 rollout closure, 2026-11-30

The 217-row Pleroma source crosswalk now has complete receipt attribution: 125 exact full-SHA matches and 92 commits covered by existing PR review receipts across 21 PRs. The prior 151 reviewed count had a 69-commit arithmetic remainder; that remainder maps to already reviewed SHA/PR dispositions. This is an accounting correction only. No patches were reread, and R266-R268 were not counted again. See the Pleroma SHA/PR crosswalk (UPSTREAM_PLEROMA_SHA_PR_CROSSWALK_2026-11-29.tsv).

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 62 | 6 | 0 | 56 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total in scope** | **2,101** | **1,001** | **100** | **1,100** |

Pleroma leads by adopted-change count (43). Fedify has the highest implementation rate among projects with at least 30 reviews (9/31, 29.0%); Pleroma is 43/220 (19.5%) and Mastodon is 38/534 (7.1%). The saved Mastodon denominator of 534 remains 16 above the reconstructed 518-commit first-parent range, so that denominator discrepancy remains open. Non-ActivityPub Discourse is excluded.

The prior R159 deployment hold is closed by the later full-canonical-FE rollouts through R536. The current R536 artifact is already live on social-b and social-a; direct readiness checks report both nodes ready and connected to two cluster members. No new deployment or runtime source change resulted from this receipt reconciliation.

R266's BE implementation is present on both live nodes: the language field and create/update casts remain in each live user.ex, and the account operation, account view, and changelog hashes match canonical. The complete live user.ex hash differs from canonical, so full BE source parity remains unclaimed; no broad overlay was attempted.

The Mastodon source-range check resolves the comparison boundary: the parent of the first saved source-inventory commit is f045f6b43fa813564ddeaeffd8d7736e0ef19835, and the pinned main head is b883ea22f980049fbcde03bd4e4e82a7bc22470f. Git counts 518 commits in that interval for both all-parent and first-parent traversal. The saved matrix denominator remains 534, a 16-entry membership difference still awaiting reconciliation. The saved arithmetic remaining count of zero does not imply that 16 extra rows are pending review; no patches were reopened.


## Mastodon source-window reconciliation, 2026-11-30

The saved matrix total of 534 is cumulative. It includes the 479 rows already present at R210 plus 55 new Mastodon review credits from R211-R268. The pinned Git range from f045f6b43fa813564ddeaeffd8d7736e0ef19835 to b883ea22f980049fbcde03bd4e4e82a7bc22470f is 518 first-parent commits. All 518 SHA identities appear in the existing audit/matrix review records, including 11 that are recorded as plain full SHAs rather than commit URLs. Five additional linked SHAs predate the range and are not part of its queue. The remaining 16-count difference is not a pending review count.

Current saved matrix counts (Total / Reviewed / Implemented / Remaining): Bonfire 196/58/0/138; BookWyrm 109/6/0/103; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 118/38/6/80; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 62/6/0/56; Pixelfed 346/91/0/255; Pleroma 220/220/43/0; total 2,101/1,001/100/1,100. Non-ActivityPub Discourse remains excluded.

This step reconciled commit identities and existing dispositions only. No patches were reread, and there was no source change, build, or rollout.

## Mastodon R537-R583 receipt correction, 2026-11-30

The prior statement that all 518 SHAs were already represented was premature. R5 found 47 exact-range commits without receipts after 30 later delta matches; a source-derived review queue also corrected a four-row omission in the initial manual list. R537-R583 reviewed and dispositioned those 47 commits once. Seventeen patches were fetched; 30 commits were screened before patch retrieval. No source transfer or implementation resulted.

The exact Mastodon main interval from f045f6b43fa813564ddeaeffd8d7736e0ef19835 to b883ea22f980049fbcde03bd4e4e82a7bc22470f contains 518 first-parent commits. Prior receipt/disposition coverage was 471/518; it is now 518/518 with zero unreceipted commits. The 16-count difference between that exact interval and the saved cumulative total of 534 remains a membership reconciliation item, not an open patch queue.

Updated saved matrix counts (Total / Reviewed / Implemented / Remaining): Bonfire 196/58/0/138; BookWyrm 109/6/0/103; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 118/38/6/80; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 62/6/0/56; Pixelfed 346/91/0/255; Pleroma 220/220/43/0; total 2,101/1,001/100/1,100. Non-ActivityPub Discourse remains excluded.

This batch added 47 commit dispositions but no cumulative row or implementation count, because the commits belong to the existing Mastodon source window and matrix total. Pleroma remains 220/220/43/0 with its completed SHA/PR crosswalk. The broader matrix backlog remains 1,100.
R536 was already deployed to social-b and social-a. At 2026-11-30T06:13:49Z, direct /readyz checks returned HTTP 200 and ready=true on both node IDs, with drain status ok and 2 connected nodes. The index, service worker, entry bundle, About chunk, and boot CSS returned HTTP 200 and matched the R536 manifest SHA-256 values on both nodes. No repeat rollout was needed.

## NodeBB source-window closeout, 2026-11-30

NodeBB `master` advanced nine commits beyond the pinned 62-commit matrix head. The combined 71-commit window now has an exact-SHA disposition for every row: 71 reviewed, zero implementations, zero remaining. The full receipt is `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/NodeBB-review-2026-11-30.tsv`; the local applicability notes are in `docs/UPSTREAM_MATRIX_NODEBB_REVIEW_2026-11-30.md`. The old saved six-review subtotal had one identifiable SHA (`b04f482e`), which was not reread, and five identities that could not be recovered. The exact 71-row receipt replaces that ambiguous subtotal instead of adding it to the new coverage.

No source change, build, test run, or deployment resulted from this window. Updated matrix counts (Total / Reviewed / Implemented / Remaining): Bonfire 196/58/0/138; BookWyrm 109/6/0/103; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 118/38/6/80; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 71/71/0/0; Pixelfed 346/91/0/255; Pleroma 220/220/43/0; total 2,110/1,066/100/1,044. Non-ActivityPub Discourse remains excluded. Gancio is next at 80 remaining.

## Gancio current-head review, 2026-11-30

Reviewed the 33 exact commits added after the saved Gancio head `d2bde631bcdd5cc9b632a30707b3a56a4f1a31fb`, through official `main` head `7974ff26f04c14dd74f1b9bccf01def1c9698337`. All 33 had zero prior exact receipt hits. The new-window review found no missing local behavior to transfer: Gancio's retry-status handling is already covered by the local ActivityPub delivery classifier, while its venue directory and nested plugin settings depend on data and admin models absent locally. Full per-SHA dispositions are in `docs/UPSTREAM_MATRIX_GANCIO_REVIEW_2026-11-30.md` and `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Gancio-review-2026-11-30.tsv`.

The saved prior Gancio subtotal remains 118/38/6/80. Adding this exact 33-commit window yields 151/71/6/80. Of the prior 38 credits, 33 have exact SHA-linked narrative receipts; five old credits remain identity-unresolved in the available local receipts. No old commit was reopened. No runtime source, build, test, or deployment changed.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 71 | 6 | 80 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total in scope** | **2,143** | **1,099** | **100** | **1,044** |

Non-ActivityPub Discourse remains excluded. Gancio is still the smallest open project and remains next; 80 older commits are still unreviewed by saved matrix arithmetic.

Gancio receipt correction, 2026-11-30: an initial note said five of the saved prior 38 reviews lacked SHA identities. The full receipt join resolves all 38 within the saved 118-commit inventory: 31 commit links plus two exact-SHA no-transfer rows in the matrix, and five release-note SHA dispositions. The JS lock disposition overlaps one matrix-linked SHA. This corrects the identity note only; no patches were reopened and the project counts do not change.

## Gancio older-window closeout, 2026-11-30

The 80 exact-SHA commits remaining in Gancio's original 118-commit window are now reviewed. The prior 38 receipts were preserved, the new 80 rows were added to Gancio-review-2026-11-30.tsv, and all 118 old-window SHAs plus the 33 newer SHAs have unique receipt coverage. Gancio is closed at 151 total / 151 reviewed / 6 implemented / 0 remaining. No new runtime transfer was needed.

The review found existing local coverage for event status display, per-event iCalendar description and image export, media MIME responses, actor identity/key validation, bounded public-address fetching, email change, and closed-registration messaging. Gancio-only Sequelize migrations, ICS import, recurrence editor, Vue/Nuxt hydration, server-side locale loader, plugin system, and Podman documentation had no direct local owner. Gancio's global blocked-actor flag and own-host port rule were not transplanted because they have no safe one-to-one mapping to the local per-user block model and active-active federation topology.

Updated matrix counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total in scope** | **2,143** | **1,179** | **100** | **964** |

Non-ActivityPub Discourse remains excluded. BookWyrm is next with 103 remaining. No BE/FE runtime source changed, build, tests, or rollout occurred for this batch. Both live BE nodes returned ready with two connected nodes, and public R536 FE asset hashes still match the deployed manifest.

## BookWyrm current-head closeout, 2026-11-30

The 109-commit saved BookWyrm window plus 17 new official-main SHAs through `417ccee31c298142054d2c4022549494136cd597` are closed: 126 total / 126 reviewed / 1 implemented / 0 remaining. Six exact-SHA prior review credits were retained; the other 120 commits were reviewed once. One useful gap was adapted from `347f0527abd9148683edd5f07cc131d21050db56`: the FE catalogue search result now shows stored BNF, LibraryThing, and VIAF identifiers as text. The canonical FE was built once and deployed to social-b then social-a; direct feature-bundle hashes match on both, public assets match the release manifest, both nodes are ready with two connected nodes, and journals show no new error candidates. Scoped rollback archives were retained and temporary staging was removed. Details: `docs/UPSTREAM_MATRIX_BOOKWYRM_REVIEW_2026-11-30.md`.

Updated matrix counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total in scope** | **2,160** | **1,299** | **101** | **861** |

Non-ActivityPub Discourse remains excluded. Bonfire is next with 138 remaining.
## Bonfire closeout, 2026-11-30

Bonfire is closed at 243 total / 243 reviewed / 1 implemented / 0 remaining. The saved 196-SHA inventory and 47-SHA current-head delta have unique coverage. Fifty-eight exact-SHA prior dispositions were retained; 185 patches were reviewed once. The one useful transfer adapts Bonfire's 1,000-result search-offset ceiling to the local BE.

The changed BE files match canonical hashes on social-a and social-b. Both nodes are ready, active, connected to two cluster members, and return empty results without continuation links for search offset 1001. Per-node rollback archives and the release plan were hash-verified. No FE source change or migration was required. The recovery pass ran no tests. Details: docs/UPSTREAM_MATRIX_BONFIRE_REVIEW_2026-11-30.md and .codex-deploy/uf-bonfire-search-depth-20261130T1450Z/deployment-receipt.md.

Useful adaptation counts currently lead with Pleroma (43) and Mastodon (38); Pixelfed is next to review with 255 remaining. Non-ActivityPub Discourse remains excluded.

Updated matrix counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total in scope** | **2,207** | **1,484** | **102** | **723** |

## Pixelfed current-head review, 2026-11-30

The 49-commit current-head Pixelfed delta through `665d9f9cc4fc63c842f7c89aa938befe212581ee` is now reviewed once. The 91 earlier reviews remain exact-SHA reconciled and were not reopened. Eight direct commits map to the delivery circuit already deployed on social-a and social-b. The remaining 255 commits are from the saved Pixelfed window. Full dispositions are in `docs/UPSTREAM_MATRIX_PIXELFED_REVIEW_2026-11-30.md` and `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Pixelfed-review-2026-11-30.tsv`.

Updated counts (Total / Reviewed / Implemented / Remaining): Bonfire 243/243/1/0; BookWyrm 126/126/1/0; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 151/151/6/0; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 71/71/0/0; Pixelfed 395/140/8/255; Pleroma 220/220/43/0; total 2,256/1,533/110/723. Non-ActivityPub Discourse remains excluded. Pixelfed stays next, then Fedify.
## Pixelfed saved-window review batch 1, 2026-11-30

An additional 30 Pixelfed saved-window SHAs were reviewed once. The exact receipt now has 79 unique rows, with 8 adapted direct commits. This batch added no implementation. IP-data/registration moderation and per-profile collection privacy are new features without local counterparts; the comment-reply visibility change is already enforced by local context APIs. The Pixelfed review summary is in `docs/UPSTREAM_MATRIX_PIXELFED_REVIEW_2026-11-30.md`.

Updated counts (Total / Reviewed / Implemented / Remaining): Bonfire 243/243/1/0; BookWyrm 126/126/1/0; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 151/151/6/0; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 71/71/0/0; Pixelfed 395/170/8/225; Pleroma 220/220/43/0; total 2,256/1,563/110/693. Non-ActivityPub Discourse remains excluded. Pixelfed is still the smallest open project; Fedify follows.
## Pixelfed saved-window review batch 2, 2026-11-30

Thirty additional exact-SHA Pixelfed candidates were reviewed. The cumulative receipt has 109 unique rows, including 49 current-head and 60 saved-window commits; the prior 91 reviews were not reopened. This batch added no implementation. Collection v1.2 has no local feature counterpart, Delete-worker spoof checks are already covered by local DeleteValidator ownership validation, and invite/registration hardening has no corresponding local route. Test, CI, testability, merge-only, and nonportable changes did not justify source transfer. No runtime source changed and no tests were run.

Updated counts (Total / Reviewed / Implemented / Remaining): Bonfire 243/243/1/0; BookWyrm 126/126/1/0; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 151/151/6/0; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 71/71/0/0; Pixelfed 395/200/8/195; Pleroma 220/220/43/0; total 2,256/1,593/110/663. Non-ActivityPub Discourse remains excluded. Pixelfed remains the smallest open project, followed by Fedify.

## Pixelfed saved-window review batch 3, 2026-11-30

Thirty further SHA-disjoint Pixelfed commits were reviewed. The combined receipt now has 139 unique SHAs (49 current-head commits and 90 saved-window commits); the earlier 91-row reconciliation remains untouched. One implementation credit was added for Pixelfed `b375e6f3cc35f452e8959a218426ee95fb930a05`: staff account search by biography and Website fields, adapted to the local Mastodon Admin Accounts API and FE hint.

Collections v1.2, admin shadow filtering, and IP/username registration-block policy lack local counterparts. Pixelfed report cleanup does not match the local report-snapshot lifecycle. Existing report-side account deletion is partially covered. Test-only, generated asset, and PHP workflow/dependency commits did not transfer.

The local BE passed production compilation with warnings treated as errors and runtime checks on both nodes. The locked FE install and production build succeeded with existing Yarn peer warnings. No tests were added or run. BE release `uf-pixelfed-admin-profile-search-20261130T1925Z-be-r1` and FE release `uf-pixelfed-admin-profile-search-20261130T1941Z-fe-r1` are running on social-a and social-b. Both direct readiness checks report two connected nodes; deployed BE manifests match canonical source, the public API and health endpoint respond, and FE-owned asset hashes match across both nodes and the public route. Replication is streaming with an active `social_b` slot. Scoped rollback archives were retained and temporary staging was removed.

Updated counts (Total / Reviewed / Implemented / Remaining): Bonfire 243/243/1/0; BookWyrm 126/126/1/0; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 151/151/6/0; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 71/71/0/0; Pixelfed 395/230/9/165; Pleroma 220/220/43/0; total 2,256/1,623/111/633. Non-ActivityPub Discourse remains excluded. Pixelfed remains next at 165 commits; Fedify follows at 468.

## Pixelfed saved-window review batch 4, 2026-11-30

Thirty more saved-window SHAs were reviewed, bringing the combined Pixelfed receipt to 169 unique rows. The prior 91-row reconciliation and earlier receipt SHAs were not reopened. This batch added no implementation credit.

The public-config CORS headers are already covered by the local endpoint-wide `CORSPlug`. Pixelfed's registration-block UI, signup IP/username policy, and block-list exchange have no matching local model. Test, generated-asset, Docker workflow, merge, and project-specific locale changes did not transfer. No runtime source changed and no tests were run.

Updated counts (Total / Reviewed / Implemented / Remaining): Bonfire 243/243/1/0; BookWyrm 126/126/1/0; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 151/151/6/0; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 71/71/0/0; Pixelfed 395/260/9/135; Pleroma 220/220/43/0; total 2,256/1,653/111/603. Non-ActivityPub Discourse remains excluded. Pixelfed remains next at 135 commits; Fedify follows at 468.

## Pixelfed saved-window review batch 5, 2026-11-30

Thirty more exact-SHA commits were reviewed with no overlap against the preceding 169-row receipt or the older 91-row reconciliation. All thirty are single-file Pixelfed language-catalog updates. Their message keys and translation context are project-specific, so no local locale changes were made. No implementation credit, runtime source change, or tests were added.

The batch receipt SHA-256 is `E4ADF09F4CC6B2495209260219151FD56915C5AEAE167A08B40C3CD86CC4D40A`; the combined 199-row receipt SHA-256 is `E4EC8E3C6359757082717955675617E1856E3A83E0BDD37B690256B7BC3EA34F`.

Updated counts (Total / Reviewed / Implemented / Remaining): Bonfire 243/243/1/0; BookWyrm 126/126/1/0; Discourse ActivityPub 3/3/1/0; Fedify 499/31/9/468; Gancio 151/151/6/0; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 71/71/0/0; Pixelfed 395/290/9/105; Pleroma 220/220/43/0; total 2,256/1,683/111/573. Non-ActivityPub Discourse remains excluded. Pixelfed remains next, followed by Fedify at 468.

## Pixelfed saved-window review batch 6, 2026-11-30

Thirty SHA-disjoint Pixelfed candidates were reviewed. The cumulative receipt has 229 unique SHAs, with 25 locale-only changes, a guest landing redesign already partially covered by the local FE, registration-block policy with no local counterpart, generated bundles, and import-order lint. This batch added no implementation and changed no runtime source. Full dispositions are in `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Pixelfed-review-2026-11-30.tsv`.

Batch receipt SHA-256: `8C3D8BA0C13CFE3E8D27DA230FDABB604D1EB70ED653FB1677B8F300A3D2B0FB`. Combined receipt SHA-256: `23874D03B6305E5977673C3C4C39CBD5B768D6F92BBE3F9E411CED89814AC1CD`.

Updated counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 320 | 9 | 75 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,713** | **111** | **543** |

Non-ActivityPub Discourse remains excluded. Close Pixelfed's remaining 75 commits before moving to Fedify's 468.

## Pixelfed saved-window review batch 7, 2026-11-30

Thirty SHA-disjoint candidates were reviewed. The 20 registration-block component commits are ancestors of merge `f854c59899bcbc0c1b3ae0a0d22fec0bb0abf3cd`, already reviewed in the prior batch, so their disposition reuses that feature comparison. The C2PA branch adds verification/signing drivers, credential persistence and migration, and protocol/API serialization; the local BE has no matching trust model or media credential schema. Neither feature was adapted. This batch added no implementation or runtime changes. Full per-SHA dispositions are in `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Pixelfed-review-2026-11-30.tsv`.

Batch receipt SHA-256: `980A4714E0246C418F2B40DC59AEEE2BE53F5CEAE67DAF7287C8F8D5219C86C6`. Combined receipt SHA-256: `75518C7931486829AB853AABFCE45DBBD5C85E70C441689BCCE96D04DF0A9969`.

Updated counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 350 | 9 | 45 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,743** | **111** | **513** |

Non-ActivityPub Discourse remains excluded. Close Pixelfed's remaining 45 commits before moving to Fedify's 468.

## Pixelfed saved-window review batch 8, 2026-11-30

Thirty SHA-disjoint candidates were reviewed. C2PA component commits reused the prior aggregate merge review. No implementation was selected: the global remote-status purge is a new retention policy, curated-registration mail has no local workflow, and CIDR-based private-address exceptions would broaden the outbound HTTP policy. The local MAU query already counts local users by `last_active_at`. No runtime source changed or tests ran. Full dispositions are in `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Pixelfed-review-2026-11-30.tsv`.

Batch receipt SHA-256: `3091FB87BB3698CBCC975F12D681F62E22530AE8599185BB558B12E1EDB1DDA2`. Combined receipt SHA-256: `765E3036A661AF1BDA54E02B59D3289043EA0A69CF6D77098F1B3B8027E1FB2F`.

The `#7931` merge includes delete-audience SHA `6363bedf34937a1a0e223ba8a2ba137640e31e24`, already present in the older review reconciliation, and signature SHA `ea65a1a12a17f3166ca4669987cb1b19ab1ac1e8`, still awaiting its candidate row. The MAU merge also contains PHP 8.5 config SHA `f414708f0876a5b2f9942f458843bb0a06fa0ab8`, inspected once as PHP-only configuration. Reuse these decisions without reopening their patches.

Updated counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 380 | 9 | 15 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,773** | **111** | **483** |

Non-ActivityPub Discourse remains excluded. Close Pixelfed's remaining 15 commits before moving to Fedify's 468.

## Pixelfed saved-window review batch 9, 2026-11-30

Reviewed the final 15 exact-SHA-disjoint Pixelfed candidates. The project now has 395/395 commits reviewed, with nine adapted commits and no remaining candidates. Locale catalogs, generated localization output, CI workflow maintenance, and PHP filesystem configuration do not transfer to the Elixir BE or canonical FE. The signature child review is reused without reopening its patch; local malformed-signature rejection and RFC9421 support already address the relevant behavior. No implementation, runtime source change, or test run occurred. Full per-SHA dispositions are in `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Pixelfed-review-2026-11-30.tsv`.

Batch receipt SHA-256: `E86EE7577CDF71F2D0EC0F74F187CE936C5E2F05BC2FC42EC4A3BE6333675037`. Combined receipt SHA-256: `D7BB035422ED04C8606C7F8A789A2D3EB0C6FC87AEE720FBBCE4FFEB2513AD3E`.

Updated counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,788** | **111** | **468** |

Non-ActivityPub Discourse remains excluded. Continue with Fedify's 468 remaining commits.

## Fedify exact-SHA baseline reconciliation, 2026-11-30

The saved inventory and changed-path index match at 499 unique Fedify SHAs. The prior matrix records 31 reviewed and nine implemented, but the existing review notes and continuity ledger link only 29 distinct inventory SHAs. Those 29 exact matches are in `.codex-deploy/upstream-useful-followup-20261123/Fedify-prior-review-reconciliation-2026-11-30.tsv` (SHA-256 `EB37C7566E1D7A5E1E5F74EFE74DEF128017229F88F32FC2F732DA7342213552`). The two remaining inherited review credits have no recoverable exact SHA in these records. No Fedify candidate patch was reopened in this reconciliation.

Retain the inherited matrix as 499 total / 31 reviewed / 9 implemented / 468 remaining, while treating two reviewed credits as unlinked. Do not select or reread candidates until those two SHAs are resolved against the prior review record; exact-SHA accounting currently identifies 29 previously reviewed candidates and 470 inventory SHAs without an exact prior reference. Inventory SHA-256: `451655569E86BB60A2297B21CE7D496D7FE70A84A634CFB853111E3D55477D95`.

## Fedify saved-window review batch, 2026-11-30

Reviewed eight exact-SHA-disjoint candidates from the saved 499-commit inventory. Two commits supplied useful timestamp behavior and are now represented by one shared BE adaptation: accept timestamps without seconds, including fractional seconds after minutes, then normalize parsed values to UTC. Six commits were not transferred because they only add upstream tests, Fresh or DenoKV-specific behavior, LogTape compatibility inside Fresh, or sponsor metadata. No previous patch was reopened.

The exact batch rows are in `.codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-2026-11-30.tsv` (SHA-256 `78aefcdd2a56bd3840c2d111d9bedc810ba4a68c51faf942972d8666a3ea2401`). The batch is disjoint from the 29 prior exact-SHA rows in `Fedify-prior-review-reconciliation-2026-11-30.tsv`; the new exact receipt covers 37 inventory SHAs total. Two inherited review credits still have no exact SHA identity, so the matrix's 39-reviewed and 460-remaining figures are arithmetic and may include those unlinked prior credits.

The two timestamp adaptations are in canonical BE and verified on social-b and social-a under release `uf-pleroma-timestamp-compat-20261130T2237Z-be-r3`. Production compilation passed with warnings-as-errors, both runtime probes passed, and both nodes report ready with two connected peers. The FE artifact required no source change; its full canonical build remains active and its key assets passed direct and public hash checks. The focused local Mix test runner remains blocked by the checkout's spaced path; production runtime checks passed on both nodes.

Updated counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 39 | 11 | 460 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,796** | **113** | **460** |

Non-ActivityPub Discourse remains excluded. The two inherited Fedify identities still need reconciliation before another Fedify candidate patch is selected, so the next step is metadata-only recovery of those exact SHAs. The effective arithmetic backlog is 460; 462 inventory SHAs currently lack a linked exact review row because the two legacy credits remain unresolved.


## Fedify prior short-SHA reconciliation addendum, 2026-11-30

The earlier exact-only reconciliation missed one prior review reference because the continuity ledger uses the 12-character prefix da58196fbdea rather than the full SHA. That prefix uniquely matches Fedify commit da58196fbdea06d6c0e5e5b042ce74d20e5da719, "Compare the full replayed payload" (2026-11-02). The reference is at unfathomably-current.md:3111. The SHA-qualified addendum is .codex-deploy/upstream-useful-followup-20261123/Fedify-prior-review-prefix-addendum-2026-11-30.tsv (SHA-256 6497705DD84F7FE85D6EB7139EB75145836723FBE3D4EF008C1D1CB4DB7C381F).

This raises linked prior inventory identities from 29 to 30. The latest eight-commit batch is disjoint, so 38 Fedify inventory SHAs now have linked review rows. One of the inherited 31 review credits remains without an identity; the existing matrix arithmetic stays 499 total / 39 reviewed / 11 implemented / 460 remaining, while 461 inventory SHAs lack linked exact rows. No candidate patch was reopened. Resolve the remaining legacy credit from metadata before selecting another Fedify patch.

## Fedify PostgreSQL expiry cleanup review, 2026-11-30

- Reviewed Fedify commit 7268a9be4d9d2b39d46dd478ed4d1990d0f5733e (2026-10-27): https://github.com/fedify-dev/fedify/commit/7268a9be4d9d2b39d46dd478ed4d1990d0f5733e.
- Upstream adds a UTC-calendar expression index for Fedify PostgresKvStore rows that store a creation timestamp and TTL interval, plus guarded index setup and a migration guide. The canonical BE has no PostgresKvStore or matching fedify_kv_v2 table. Comparable local cleanup stores explicit valid_until or expires_at columns. OAuth and authorization cleanup indexes already order those timestamps with IDs; shared rate-limit cleanup uses its expires_at index, ordered bounded batches, and SKIP LOCKED. No expression-index adaptation applies, so no BE/FE source changed.
- Exact batch receipt: .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-2-2026-11-30.tsv (SHA-256 8B36D0D57EA65357A3379149BA270811AE782D7C03145E146B667384C1F944C4); JSON receipt: Fedify-review-receipt-2-2026-11-30.json (SHA-256 33C6D8437ECA4728E685B24A13917182C0E12A39F8511A8948750F1F9051FB44).
- Counts (Total / Reviewed / Implemented / Remaining): Bonfire 243/243/1/0; BookWyrm 126/126/1/0; Discourse ActivityPub 3/3/1/0; Fedify 499/40/11/459; Gancio 151/151/6/0; Mastodon 534/534/38/0; Mbin 14/14/3/0; NodeBB 71/71/0/0; Pixelfed 395/395/9/0; Pleroma 220/220/43/0; total 2,256/1,797/113/459. Non-ActivityPub Discourse excluded.
- Exact SHA rows now identify 39 Fedify inventory commits: 30 prior identities, eight in batch 1, and this commit. One inherited review credit remains unlinked, so 460 inventory SHAs still lack linked rows and the arithmetic 459 remaining may overlap that legacy credit. No tests, build, or deployment ran because no product source changed.

## Fedify release metadata review batch 3, 2026-11-30

Reviewed five exact-SHA-disjoint Fedify commits dated 2026-10-24. Their patches only add release-note headings and advance version metadata across Fedify Deno/npm package manifests, preparing versions 2.0.36, 2.1.32, 2.2.21, 2.3.16, and 2.4.6. The canonical BE and FE do not use Fedify packages or publish a corresponding package, so there is no transferable runtime change.

The exact commit rows are in .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-3-2026-11-30.tsv (SHA-256 
131545A6696A2F7407D1D3C27AEDFECCE27F75C998816A44345BFCB24794EF26
). The JSON receipt SHA-256 is 
E5CB263DCAEAE76A11C161CF8BC72E6DF99C780000D0CDE63FE684126579D039
. All five full SHAs were absent from the linked review receipts. One inherited Fedify review credit remains unidentified and could overlap an unmatched inventory SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 45 | 11 | 454 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,802** | **113** | **454** |

The matrix arithmetic counts 45 Fedify reviews, while 44 inventory SHAs have exact linked review rows and one legacy credit is unresolved. Exact unmatched inventory is 455; unique reviewed and remaining totals are therefore uncertain by one. No BE/FE source, tests, build, or deployment changed in this batch.

## Fedify API and vocabulary review batch 4, 2026-11-30

Reviewed five exact-SHA-disjoint Fedify commits. The API-values commit changes Fedify-specific public enum spellings and converts them at the queue boundary while preserving its existing wire format. Its actorless-rejection test asserts a runtime guard already present in that parent code; the commit changes the reason spelling rather than adding that guard. Its PR merge commit has the same patch and no separate behavior. The other changes document Fedify CLI diagnostics, add graph-aware cloning for lazily hydrated vocabulary objects, and serialize Windows schema-copy hooks in Fedify vocab-tools.

No transfer applies to the canonical BE/FE. There is no corresponding Fedify principal API or CLI; BE ActivityPub maps and structs are immutable, so mutable vocabulary graph cloning is unnecessary; FE builds with Vite and does not build the Fedify vocab-tools package. The complete exact-SHA dispositions are in .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-4-2026-11-30.tsv (SHA-256 
842C81E3646AC219F3B95C0A8444A304CE67D21EB991DCD3108A1BAF9C28103D
). JSON receipt SHA-256: 
02A2AC340E40FA9932B87C02B2B87D7DB98DA00E8469CCA48EBE44BAC777AE00
.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 50 | 11 | 449 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,807** | **113** | **449** |

The matrix arithmetic includes one inherited review credit with no SHA identity. There are 49 exact-linked Fedify SHAs after this batch and 450 inventory SHAs without linked exact rows. The legacy credit may overlap a reviewed row, so unique coverage and remaining are uncertain by one. No product source, tests, build, or deployment changed in this batch.

## Fedify bootstrap and expiry-index review batch 5, 2026-11-30

This batch records 18 Fedify commits. The first two were patch-reviewed in the previous turn and are carried forward without reopening their patches. The other 16 were reviewed from the official upstream patch series during this batch. All 18 are absent from the 49 known exact-linked prior SHA receipts. One inherited review credit still has no recoverable SHA and could overlap one of the unmatched inventory commits, so unique coverage remains uncertain by one.

No transfer applies. These commits consolidate Cloudflare queue tests, add a Fedify CLI skill and harden its package checkout, move Fedify vocabulary generation and CI bootstrap between Node and Deno, remove unused Fedify dependencies, and adjust Fedify-only test assertions and documentation. The PostgreSQL index changes concern runtime provisioning and planning of a Fedify PostgresKvStore expression index. Canonical BE cleanup uses explicit timestamp columns, bounded jobs, and purpose-built ordered indexes; there is no matching index-provisioning path in the BE or FE. No product source, tests, build, or deployment changed in this batch.

The TSV receipt is `.codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-5-2026-11-30.tsv` (SHA-256 `E7CBB5E5D71D6303125AA50B2A2CE47E8E2A2E0D0A0A8F175FE6A6069E844129`). The JSON receipt SHA-256 is `1E70AE6FE6125601535062169FC4584004DED4214756F64D8074748FC77D960C`. It identifies 67 exact-linked Fedify SHAs and 432 unmatched inventory rows; the matrix arithmetic includes the inherited unlinked credit.

Updated counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 68 | 11 | 431 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,825** | **113** | **431** |

Discourse non-ActivityPub remains excluded. Fedify's 68 reviewed and 431 remaining are matrix arithmetic; exact unique coverage and backlog may each differ by one while the inherited review credit remains unidentified. No source, test, build, or deployment changed.

## Fedify 2.4.6 integration merge review batch 6, 2026-11-30

Reviewed the exact SHA `54e6d1c23d497d522468953be6d42fb29694a009`, a 152-path release integration merge. The useful invariants are already represented locally where the systems overlap: BE fetches validate requested/canonical object IDs, object and final-response origins, and collection references; actorless FEP-7aa9 FeatureRequest requests require a verified direct signer, same-origin activity ID, and local collection-owner authorization; outbound delivery retries share one `DocumentBudget`. Fedify's portable DID/gateway proof model, atomic-KV contract, JSON-LD context snapshots in queued messages, FEP-f799 tooling, and framework/observer interfaces have no direct BE/FE counterpart to port from this aggregate merge. No separate transferable source change applies.

The exact-SHA review is disjoint from 67 existing linked Fedify receipts. The inherited unlinked review credit remains unresolved. Receipt TSV: `.codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-6-2026-11-30.tsv` (SHA-256 `EA87AB114CBF87B132DEBA879DFA75692C93C5D7905A9122B733DF55FD74DF41`). JSON receipt SHA-256: `09AC3F94792BD4BB20431B678155C30FC70E68759684B22D9F8A99B240202304`. The receipt now links 68 exact Fedify SHAs; 431 inventory SHAs lack a linked exact row. No product source, tests, build, or deployment changed.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 69 | 11 | 430 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,826** | **113** | **430** |

Discourse non-ActivityPub remains excluded. The one inherited Fedify review credit still lacks an identity, so unique reviewed/backlog counts may differ from matrix arithmetic by one. Continue with the next Fedify inventory SHA absent from the exact receipts.

## Fedify maintenance release chain review batch 7, 2026-11-30

This batch records ten exact-SHA-disjoint commits: five release metadata commits, four maintenance-tag merges in the already reviewed 2.4.6 release chain, and the backfill-origin security fix. The release commits change changelog release dates and remove consumed change fragments. The four merges combine Fedify runtime, portable-signing, attachment/JSON-LD, backfill, and generated-vocabulary work; no separate BE/FE patch transfers from those aggregate merges. Local BE uses its own activity serializers and worker-per-recipient delivery path, and already has shared HTTP budgets and strict remote-object identity/origin checks. The standalone backfill-origin fix is likewise already covered by the canonical BE's requested/canonical ID, object-origin, final-response-origin, and collection-reference checks. No product source, tests, build, or deployment changed.

Receipt TSV `.codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-7-2026-11-30.tsv` SHA-256 `C909673548672B257204EF9FF66B574CF09DDAEE025DA212D729BCFD0F6AB819`; JSON receipt SHA-256 `8E32CDE1D5D796C52605BD98716C1C7D7AA3BC3812228A626386F0BD6881587A`. The batch is disjoint from the 68 prior exact-linked Fedify SHAs. The one inherited unlinked review credit remains unresolved. The combined receipt now links 78 exact Fedify SHAs; 421 inventory SHAs lack a linked exact row.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 79 | 11 | 420 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,836** | **113** | **420** |

Discourse non-ActivityPub remains excluded. Because one inherited Fedify review credit still has no SHA identity, unique reviewed/backlog totals may differ from matrix arithmetic by one. Continue with the next inventory SHAs absent from all exact receipts.

## Fedify review batch 8, 2026-11-30

- Recorded ten exact-SHA-disjoint commits. The NodeInfo, WebFinger, outbound-delivery, backfill-origin, embedded-object-origin, and portable-verifier merges were checked against prior exact component receipts; overlapping source work was already reviewed and, where applicable, implemented. The standalone advisory-link updates and atomic key-value documentation add no product behavior. No new BE/FE source change applies.
- The vocab-clone lint rule is the same Fedify-specific area previously reviewed at ac050b058f70729c1eb350c7817ad14f30c02766; portable-verifier cloning has no matching API in the local BE/FE. Node.js DNS-slot tuning has no direct OTP resolver equivalent. Existing local coverage includes bounded NodeInfo and WebFinger lookups, delivery budgets across retries, and remote object origin containment.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-8-2026-11-30.tsv SHA-256 5D7FB724A3689CBB655E14DDF0475846ADBFA2712E85C0B850E7BCE6507EE43F; JSON receipt SHA-256 E4A6A361F4090B346817DB0C0809C707FADFB2FEAC7C8445D606503B07004DC7. The batch is disjoint from 78 prior exact-linked Fedify SHAs. Exact linked total is now 88; 411 inventory SHAs lack an exact linked row. The one inherited unlinked review credit remains unresolved.
- No product source, tests, build, or deployment changed.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 89 | 11 | 410 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,846** | **113** | **410** |

Discourse non-ActivityPub remains excluded. Unique Fedify reviewed/backlog totals may differ from matrix arithmetic by one because the inherited review credit has no SHA identity. Continue with the next inventory SHAs absent from all exact receipts.

## Fedify review batch 9, 2026-12-01

- Reviewed the ten newest exact-SHA-disjoint commits in the saved Fedify inventory. They cover a Fedify lint-rule alias fix, Astro and NestJS package integration, D1 and atomic key-value documentation, FEP-f799 vocabulary/parsers, PostgreSQL 18.7 expiry-index detection, and Fedify's Redis atomic adapter. The two feature merges were checked for local interfaces and for behavior already present in the canonical BE.
- No product source, tests, build, or deployment changed. The FEP-f799 parser exposes unverified claims and does not authenticate notices or suspend delivery. The PostgreSQL fix targets Fedify's TTL expression index; local migrations contain no `AT TIME ZONE` expression index and already inspect stored expressions or normalize index definitions. The local BE has no Fedify Redis/KV adapter, and the local FE uses Vite without the upstream Astro or NestJS package integrations.
- Receipt TSV `.codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-9-2026-12-01.tsv` SHA-256 `7605A95D4711852B8DB618B366FD3C599ACA65A68D23917C4EDE39EDEEA52BF9`; JSON receipt SHA-256 `AF748837D671253695817DE73C7DFE6A7BB227B87559F29CAB4E278D6EDC8F3A`. The batch is disjoint from 88 exact-linked Fedify SHAs. Exact-linked total is now 98; 401 inventory SHAs lack an exact linked row. One inherited review credit remains unlinked.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 99 | 11 | 400 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,856** | **113** | **400** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 98 reviewed / 401 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, `91fbfd97b4acf8f6d5c28bfc832b837adc544ffe`.


## Fedify review batch 10, 2026-12-01

- Recorded ten exact-SHA-disjoint components from the Redis atomic-store PR and its PostgreSQL expiry-index follow-up. The Redis changes add adapter-specific atomic batches, command permissions, Cluster fixture identity checks, Redis-version conformance gates, and test-only fixture changes. Their core adapter was already reviewed in the #1434 merge receipt; the PostgreSQL behavior was already reviewed in #1435. Component identities are linked here without reopening those merge patches.
- No product source, tests, build, or deployment changed. Canonical BE has no Redis/Redix adapter or Fedify KvStore API. The retry note describes CAS replay behavior that has no local CAS call site; the PostgreSQL follow-up targets a Fedify TTL expression index absent from local migrations.
- Receipt TSV `.codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-10-2026-12-01.tsv` SHA-256 `336D845FC1143B65493BC2AA7CD41C1D150C3CDAD2D20703018E0FB157279ED7`; JSON receipt SHA-256 `A5BDEF6AE6066257850CD97BD466F099F61B2BC04C9D9C904C79838A22D240B1`. The batch is disjoint from 98 exact-linked Fedify SHAs. Exact-linked total is now 108; 391 inventory SHAs lack an exact linked row. One inherited review credit remains unlinked.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 109 | 11 | 390 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,866** | **113** | **390** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 108 reviewed / 391 unmatched. Continue with the next exact-unlinked Fedify inventory SHA.

## Fedify review batch 11, 2026-12-01

- Reviewed ten exact-SHA-disjoint commits around the Workers D1 atomic key-value store. The #1432 merge and its component patches cover bounded multi-key snapshots and mutations, D1 transaction guards, SQLite name-resolution and key-collation constraints, and D1-specific documentation. Those features use Cloudflare D1/SQLite interfaces absent from the canonical PostgreSQL/Ecto BE. The PostgreSQL 18.7 expiry-index follow-up repeats behavior already reviewed under #1435; no matching Fedify TTL index exists locally.
- The #91572 main-to-feature synchronization merge adds no separate local behavior. Its constituent changes remain individual inventory entries for exact-SHA review. Component commits for #1432 were linked to the aggregate patch review rather than reread as independent implementations.
- No canonical BE/FE product source, tests, build, or deployment changed. Existing dirty source-tree state was preserved.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-11-2026-12-01.tsv SHA-256 49C79FE33CC67EECD1AC31E08AC2ACA524DC334F1914C4CD18841F6F4D868BAD; JSON receipt SHA-256 EA6877158D8798BADCFD0C5C0AB65A2614ADBD925FCB6019FFC74098CE7FE415. The batch is disjoint from 108 exact-linked Fedify SHAs. Exact-linked total is now 118; 381 inventory SHAs lack linked exact receipts. One inherited review credit remains unlinked.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 119 | 11 | 380 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,876** | **113** | **380** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 118 reviewed / 381 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, d693621d1696ff4b01a91454525d33972f19f98f.

## Fedify review batch 12, 2026-12-01

- Reviewed ten exact-SHA-disjoint Fedify inventory commits spanning the PostgreSQL and MySQL atomic KV adapters, a VitePress/Shiki documentation build update, and adapter-specific follow-ups. The #1429 PostgreSQL implementation uses table locks for bounded atomic multi-key snapshots and mutations; despite the shared database engine, canonical BE has no generic KV API, and the inspected Cachex paths already serialize their relevant per-node admission/cache sections. The #1433 MySQL implementation, MariaDB CI, test fixes, and documentation have no local MySQL adapter or matching package/runtime path.
- The D1 binary-comparison component is an ancestor of the #1432 merge reviewed in batch 11, and its BINARY comparisons are present in that merge tree. MySQL component SHAs are linked to the #1433 aggregate patch in this batch. The #1439 VitePress/Shiki memory optimization targets Fedify documentation tooling; canonical FE uses Vite/React without VitePress or Twoslash.
- No canonical BE/FE product source, tests, build, or deployment changed. Existing dirty source-tree state was preserved.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-12-2026-12-01.tsv SHA-256 CEBD51D6C157F4DA92067D8AF241D76DB8BD96B22E8156AFFCB79F5256CA2657; JSON receipt SHA-256 B285689498284CBA3D0B5602FEFF0117B1D9FDD90EFC1704268756B86EA4B46D. The batch is disjoint from 118 exact-linked Fedify SHAs. Exact-linked total is now 128; 371 inventory SHAs lack linked exact receipts. One inherited review credit remains unlinked.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 129 | 11 | 370 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,886** | **113** | **370** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 128 reviewed / 371 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, f26f91ed31284841c8abe58a8ed214b4ab25e185.

## Fedify exact-SHA cross-link batch 13, 2026-12-01

- Linked ten previously unreceipted inventory SHAs to aggregate merges reviewed in earlier batches: #1435, Fedify 2.4.6, #1429, and #1439. These component commits are exact SHA dispositions, not ten additional implementation reviews. Their merged behaviors were already screened against canonical BE/FE; no transfer applies.
- Ancestry and merged-tree checks linked the FEP-f799 parser commits to #1435, the backfill loader clarification to the 2.4.6 merge, the VitePress/Shiki components to #1439, and the PostgreSQL CAS components to #1429. The local outbox backfill already hands identifiers to the bounded fetcher, which validates requested and final response origins.
- Four component patch URLs were opened before checking merge ancestry; the subsequent ancestry check showed those changes were already represented by the earlier merge reviews, so no separate behavior review was performed. The other six component identities were linked from Git ancestry and existing merge receipts.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-13-2026-12-01.tsv SHA-256 EFC6A58B8175AB011BD9C6EAEC03B6737AF7ABF8CDEB92637AFD80EA708BF7F2; JSON receipt SHA-256 6003C0FFC5467CD21CC2673B05560B3AD206A97648B22DC2E80BC28EBB6369C5. The batch has zero SHA overlap with 128 exact-linked Fedify commits. Exact-linked total is now 138; 361 inventory SHAs remain without linked exact receipts. One inherited review credit remains unlinked.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 139 | 11 | 360 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,896** | **113** | **360** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 138 reviewed / 361 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, bfa1ac2a7f1b45b25f8b9d8cd0356141030a484e.

## Fedify exact-SHA cross-link batch 14, 2026-12-01

- Linked ten previously unreceipted inventory SHAs to the Fedify 2.4.6 integration merge reviewed in batch 6. Ancestry checks found all ten already covered, including the PostgreSQL atomic-KV changes and PGlite merge #1431. No patches were fetched or reopened.
- These changes depend on Fedify KV-store adapters and their database-specific relations, transaction, and test behavior. Canonical BE uses Ecto schemas and has no corresponding Fedify KV adapter, so no behavior transfer applies.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-14-2026-12-01.tsv SHA-256 A9D23FC9BAD11FDCCF56C036C1EAC671274DCB6815663924C0382885C925573F; JSON receipt SHA-256 B0FB56290BCDFBE0C10779BC5B9E4827C217399E50A65E0540117E7CF1311F9E. Exact-linked Fedify SHAs: 148; unmatched inventory SHAs: 351. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 149 | 11 | 350 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,906** | **113** | **350** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 148 reviewed / 351 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, ba14fc04c70943323c66be4a8a2aed0d83a190cb.

## Fedify exact-SHA cross-link batch 15, 2026-12-01

- Linked ten more previously unreceipted SHAs to the Fedify 2.4.6 merge reviewed in batch 6. Git ancestry confirms all ten are included; no component patches were reopened.
- The changes cover PostgreSQL/PGlite/SQLite atomic KV adapters, Fedify build tooling and formatter metadata, FEP-f799 delivery-suspension JSON-LD parsing, srvx package metadata, and attachment-array interop. Canonical BE has no Fedify KV or FEP-f799 suspension parser; its fetch path already shares a bounded DocumentBudget, and its ActivityPub builders retain attachment lists. No transferable change was identified.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-15-2026-12-01.tsv SHA-256 
43E2295CAF518F62A3DCCB34A9A05245368AE0D3BC20972610C97155071ADD7C
; JSON receipt SHA-256 
1FEBB296385D66E3AF73FAC6EED7CCAB0AB62ED13B95B279EC380CCCDFD32977
. Exact-linked Fedify SHAs: 158; unmatched inventory SHAs: 341. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 159 | 11 | 340 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,916** | **113** | **340** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 158 reviewed / 341 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, e6da1becd82163f60a89e74cc3ad46c11b920449

## Fedify exact-SHA cross-link batch 16, 2026-12-01

- Linked ten further inventory SHAs to the Fedify 2.4.6 aggregate merge reviewed in batch 6. Git ancestry confirms all ten are included; no component patches were reopened.
- The changes add FEP-f799 parser vocabulary/tools, SQLite KV operations and migration guidance, Deno/linter tooling updates, and SvelteKit/Fresh example changes. Canonical BE has no FEP-f799 delivery-suspension parser or Fedify KV adapter, and the example/tooling changes have no product counterpart.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-16-2026-12-01.tsv SHA-256 
972101B4EB47156529A6F0AA524A88574DCACFBC8ECFC9AA95B206CAED1C1732
; JSON receipt SHA-256 
87B5489EC8F3B7D666F6888466F219BD6BE50F109653E3EEC6C2BE28CA20EE0A
. Exact-linked Fedify SHAs: 168; unmatched inventory SHAs: 331. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 169 | 11 | 330 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,926** | **113** | **330** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 168 reviewed / 331 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
70080c3051df38470c052e04432e05e261a11d28
.

## Fedify exact-SHA cross-link batch 17, 2026-12-01

- Linked ten more exact SHAs to the Fedify 2.4.6 merge reviewed in batch 6. All ten are ancestors of that merge. No component patches were reopened.
- The group includes Deno/KV and test-tooling changes plus PR #1416, which adds optional ancestor-based discovery of conversation collections. The local context routes query already stored posts; ActorOutboxBackfillWorker intentionally limits remote work to the outbox root and first same-origin page, and no current consumer requires ancestor traversal. No transfer applies.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-17-2026-12-01.tsv SHA-256 
64559FA47076513E509A82CA4D8F8B4696A037CCD3D1B14ACBE8A2D452F6D357
; JSON receipt SHA-256 
118FC53441B54480F743F81E00E7209FBA915FBAEDC8C8F8F2375617A9382238
. Exact-linked Fedify SHAs: 178; unmatched inventory SHAs: 321. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 179 | 11 | 320 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,936** | **113** | **320** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 178 reviewed / 321 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
188f8ec522c89749fbe7a14081b8f9081e4b13a0
.

## Fedify exact-SHA cross-link batch 18, 2026-12-01

- Linked ten more exact SHAs to prior aggregate reviews. Nine are components of PR #1416, whose optional ancestor-based conversation discovery was compared with local backfill in batch 17; one is a NestJS module entry-point fix. No component patch was reopened.
- These changes refine Fedify-only reply traversal, provenance and parser recovery. Local context routes query stored posts, and the actor backfill intentionally stops after the first same-origin page, so the extra traversal has no current consumer.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-18-2026-12-01.tsv SHA-256 
BF6C6416AAFAE3F20DED1B0C63239D195C6A9D5A14E800626CE5B31A85AA3AAB
; JSON receipt SHA-256 
8D0E01EBDB29F9642525AFCDDF290DA5998F3FA0D91FAF053E20692D829A03BB
. Exact-linked Fedify SHAs: 188; unmatched inventory SHAs: 311. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 189 | 11 | 310 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,946** | **113** | **310** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 188 reviewed / 311 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
01cd458373ecb799b471f8486b6f39d9b301ba76
.

## Fedify exact-SHA cross-link batch 19, 2026-12-01

- Linked ten further exact SHAs to PR #1416, whose optional ancestor-based backfill discovery was compared with local behavior in batch 17. All ten are ancestors of that merge; no component patch was reopened.
- The changes refine Fedify reply traversal, request-budget continuation, provenance and loader strategy handling, plus documentation. The local actor backfill remains root-and-first-page by design, with bounded item and interval configuration; the added traversal has no current consumer.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-19-2026-12-01.tsv SHA-256 
EB65C72769934F9B58F78F8BD34BC52DA804EF65ECC813C3A4A9FA473EB90A8E
; JSON receipt SHA-256 
7818705F096AF2A6A3D73B93AA20851931222057FC138B5728F15B13DD158EC0
. Exact-linked Fedify SHAs: 198; unmatched inventory SHAs: 301. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 199 | 11 | 300 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,956** | **113** | **300** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 198 reviewed / 301 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
570a9c0bba42a8c1616d018e093cb3c3925fb173
.

## Fedify exact-SHA cross-link batch 20, 2026-12-01

- Linked ten further exact SHAs to prior aggregate reviews: the #1416 conversation-discovery merge, the #1395 atomic-KV merge, or Fedify 2.4.6. No component patch was reopened.
- The raw-property writer change was compared with local bounded extension preservation in CustomObject and ActorExtensions; local BE uses maps rather than generated typed vocabulary objects. The cached-context fix has no local analog because remote JSON-LD contexts are not dynamically expanded here. The remaining changes are database-specific atomic KV operations.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-20-2026-12-01.tsv SHA-256 
E86C352E1A2C4D94B444096BB2BC1B8A90A2D12E2B608220C3EC69EA121D4EFE
; JSON receipt SHA-256 
EF1EB37729846636B75E802D38E7C0D67C1BC0593AB000F1280CF632CBBE7D1F
. Exact-linked Fedify SHAs: 208; unmatched inventory SHAs: 291. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 209 | 11 | 290 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,966** | **113** | **290** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 208 reviewed / 291 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
b6cb4b7dc7c52a0b92993be910c899224656b81b
.

## Fedify exact-SHA cross-link batch 21, 2026-12-01

- Linked twenty exact SHAs to prior reviews: #1395 atomic KV, #1422 attachment interop, #1420 raw-property writers, or the Fedify 2.4.6 aggregate merge. Relevant merge diffs and local counterparts were checked; no component patch was reopened.
- The LD-signature fix concerns legacy Linked Data Signature verification, which canonical BE does not implement; its HTTP signatures and W3C JCS Data Integrity proofs are separate paths. Attachment arrays already remain lists in local ActivityPub maps. Raw-property writes overlap existing bounded CustomObject/ActorExtensions handling. D1, atomic KV, exporter and toolchain updates have no matching local runtime.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV .codex-deploy/upstream-useful-followup-20261123/Fedify-review-batch-21-2026-12-01.tsv SHA-256 
2BAB320F143954D2E397BCA5BEB79182FD2A99649D70D8989DE7D56769D41EAD
; JSON receipt SHA-256 
7EEC0FC0C667D0BD49B37B005C2F44BDD8E586B3D2E51B887B366598C626AD98
. Exact-linked Fedify SHAs: 228; unmatched inventory SHAs: 271. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 229 | 11 | 270 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **1,986** | **113** | **270** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 228 reviewed / 271 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
c6c2c6fb7493b79c89fd397241e4a0e50f99a7fa
.

## Fedify exact-SHA crosslink batch 22, 2026-12-01

- Linked twenty exact SHAs to prior reviewed aggregates covering legacy LD signatures, span export, Node/Next integrations, and Fedify 2.4.6. No component patch was reopened.
- Fedify #1396 adds generic history-first context backfill. The canonical BE already has a specialized FEP-f228 path: it prefers same-origin contextHistory collections, caps pages and items, checks public visibility and thread distance, and queues ordinary contained fetches. Earlier batch 17 wording missed this existing consumer; the corrected disposition and source references are recorded in the accompanying correction artifact.
- The local path is not full FEP-171b support. The upstream generic fallback to a context collection and traversal of missing ancestors are separate behaviors; this batch does not establish a safe reason to add them.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV SHA-256 
5FDA9BC65F08647DC9CB820D33FAFEBF2FA488D4657E12C7C48F0BB64F37533E
; JSON receipt SHA-256 
65D063025EF14E1A365E51A0C30F823680320DCB246364136F44E3693856C5D5
. Correction artifact SHA-256 
301A1793634E24479203DF889F7F4FCF8E6112E3571B83C46F93E51609AB77B5
. Exact-linked Fedify SHAs: 248; unmatched inventory SHAs: 251. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 249 | 11 | 250 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,006** | **113** | **250** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 248 reviewed / 251 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
875fd53fd55b0ab75c5a690ea0bd48108d64562b
.

## Fedify exact-SHA crosslink batch 23, 2026-12-01

- Linked twenty further exact SHAs to reviewed aggregates. Most are components of #1396 history-first backfill; others cover legacy LD signatures, Next.js/Node tooling, or vocabulary decoding.
- The #1396 group was compared with the local FEP-f228 consumer. Canonical BE already accepts inbound contextHistory references, fetches same-origin public reply collections within page/item limits, and sends their members through ordinary contained fetches. Local outbound context URLs already expose context collections. Embedded-object isolation, Fedify decoder behavior, and adding full FEP-171b publication require separate contracts and do not justify source changes in this migration.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV SHA-256 
BFA2FD87ADB843D176E45EB6CAA1FD45692C3569E40BFDC3922E1979411582E6
; JSON receipt SHA-256 
D2552CAEB3036E7B1372DC67FE198F0F51DE91CBDD7F034C97711143E8CE8420
. Exact-linked Fedify SHAs: 268; unmatched inventory SHAs: 231. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 269 | 11 | 230 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,026** | **113** | **230** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 268 reviewed / 231 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
bdf65a3578ebcedf0ee2d5ca9e3f586f9e30d470
.

## Fedify exact-SHA crosslink batch 24, 2026-12-01

- Linked twenty additional exact SHAs to prior reviewed merges: #1397 cached-context isolation, #1420 raw vocabulary properties, or the Fedify 2.4.6 aggregate.
- The code changes refine Fedify JSON-LD context internals and generated vocabulary helpers; local BE does not dynamically expand remote contexts and already uses bounded map-based extension preservation. The remaining commits are formatter, package, and Windows tooling maintenance.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV SHA-256 
382AC615492D15B1D57CE7D1FF2B985426605280C90840A03F1C88FF54E9D1F5
; JSON receipt SHA-256 
05A6AF7095C7BFDDB9F7BC6066C8905FCCDF2C898FE67C99FBC329B922571563
. Exact-linked Fedify SHAs: 288; unmatched inventory SHAs: 211. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 289 | 11 | 210 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,046** | **113** | **210** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 288 reviewed / 211 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
3c415ed2de3d6485aac08967f89cb9112226f22e
.

## Fedify exact-SHA crosslink batch 25, 2026-12-01

- Linked twenty further exact SHAs to the Oxfmt tooling merge or the Fedify 2.4.6 aggregate already reviewed in batch 6.
- Changes cover formatter migration, TypeScript generated vocabulary and type tests, package checks, and Fedify-specific fanout/task orchestration. Canonical BE uses Elixir/Oban and canonical FE does not use the Fedify Node/Astro integrations.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV SHA-256 
EE529249035E30EBB56B9C7FD023300FDEC2633BC3CB0BC580EF76639FFBDF64
; JSON receipt SHA-256 
2B347FEE2DF65D1A26BA373FB92BB66D2DBE3C5DF4567E5FD6E613C1C75DF684
. Exact-linked Fedify SHAs: 308; unmatched inventory SHAs: 191. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 309 | 11 | 190 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,066** | **113** | **190** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 308 reviewed / 191 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
5cdba4678b25686f795aab4ddb90f7223fe77a0f
.

## Fedify exact-SHA crosslink batch 26, 2026-12-01

- Linked twenty more exact SHAs to Fedify 2.4.6 and #1388 fanout reviews.
- The feature changes affect Fedify Worker queue startup, TypeScript/JavaScript lint and test rules, JavaScript OpenTelemetry, and a Next.js favicon template. Canonical BE uses Oban and its own Telemetry integration; canonical FE has no Next.js server template.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV SHA-256 
07B81CD30D87AEDF385A7875BE0D0146EAC3E25A3B511BCF46A1C928A597D021
; JSON receipt SHA-256 
E9AB4DF77392DDDC1C8FF7F76270AAF0C6DACC45946F4AFA313FCA53EFA52EE9
. Exact-linked Fedify SHAs: 328; unmatched inventory SHAs: 171. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 329 | 11 | 170 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,086** | **113** | **170** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 328 reviewed / 171 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
357151d4d53c150e6bf46ecefc2ec806d1af7a46
.

## Fedify exact-SHA crosslink batch 27, 2026-12-01

- Linked twenty exact SHAs to the Fedify 2.4.6 aggregate or the #1388 fanout merge. The group is mostly lint policy, plus Next.js favicon behavior and the outbound observer interface.
- #1359 outbound observers were already covered by batch 6. Its full merge diff was accidentally opened while checking the feature summary and the output was truncated; no new behavior review was performed. The existing BE remains an application with Oban delivery jobs, not a framework consumer for Fedify observers.
- No canonical BE/FE product source, tests, build, or deployment changed.
- Receipt TSV SHA-256 
46C92CB362F1FA775C5587A07022B7875ACDA5581110316F5610B40DEBCCCF2C
; JSON receipt SHA-256 
1F9C5A6A9A31D19A7B2B354E6C4B1FE6D35E93E9D2131FFFC67AC14821F8D0DD
. Exact-linked Fedify SHAs: 348; unmatched inventory SHAs: 151. One inherited review credit remains without an exact SHA.

Counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 349 | 11 | 150 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,106** | **113** | **150** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 348 reviewed / 151 unmatched. Continue with the next exact-unlinked Fedify inventory SHA, 
1e6f49396baba70d89757ea785e5496f807aa3ea
.

## Fedify exact-SHA cross-link batch 28, 2026-12-01 03:15 UTC

- Linked twenty previously unreceipted SHAs to the Fedify 2.4.6 integration merge already reviewed in batch 6. All twenty passed an ancestor check against that aggregate; no component patch was reopened. Subjects span activity-reference preservation, provenance and worker handling, outbound observation, favicon behavior, and supporting tests or guidance. The prior aggregate review found no separate BE/FE source adaptation.
- No product source, tests, build, or deployment changed.
- TSV receipt SHA-256: 6F5DEE50F404D5D13D27B1518DA6F2D1EB33FB4D80AAA9BC07068661C2D5CD27. JSON receipt SHA-256: 4B965AE00F2F87638E6A8C69321995936EEBF77CEC9D1F672E26F51D7F9FE28D.
- Exact-linked Fedify SHAs: 368; unmatched inventory SHAs: 131; one inherited review credit remains unlinked. Matrix arithmetic: 2,256 total / 2,126 reviewed / 113 implemented / 130 remaining.
- Next exact-unlinked Fedify candidate: cc4eb2d12d6a21ec9573c0ec90d15776c9c5ba95.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 369 | 11 | 130 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,126** | **113** | **130** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 368 reviewed / 131 unmatched.
## Fedify exact-SHA cross-link batch 29, 2026-12-01 03:17 UTC

- Linked twenty previously unreceipted SHAs to the Fedify 2.4.6 integration merge already reviewed in batch 6. All twenty passed an ancestor check; no component patch was reopened. The set is primarily the outbound-observer reporting API, with SVG/favicon handling, a Fedify worker signature, and supporting documentation. The earlier aggregate review found no compatible local observer interface or separate BE/FE source adaptation.
- No product source, tests, build, or deployment changed.
- TSV receipt SHA-256: C25DAB73EC4DF9C22A0F799B319A3A9DA5B96558B760B24A9E5D3E81D1EB3B62. JSON receipt SHA-256: 5B144A0A4453FA2A5B78E45F1DBE89E384DABCA37C90BB6066072F87F216F3BA.
- Exact-linked Fedify SHAs: 388; unmatched inventory SHAs: 111; one inherited review credit remains unlinked. Matrix arithmetic: 2,256 total / 2,146 reviewed / 113 implemented / 110 remaining.
- Next exact-unlinked Fedify candidate: 208795da67b8075cc5ac0db915723bf814533817.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 389 | 11 | 110 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,146** | **113** | **110** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 388 reviewed / 111 unmatched.
## Fedify exact-SHA cross-link batch 30, 2026-12-01 03:19 UTC

- Linked twenty previously unreceipted SHAs to the Fedify 2.4.6 integration merge already reviewed in batch 6. Every SHA passed an ancestor check. These commits build the outbound-observer and correlation interface, including attempt, request, provenance, and preparation reporting. The canonical BE uses structured publisher records and independent Oban jobs, with no matching Fedify observer hook; no separate BE/FE adaptation applies.
- No product source, tests, build, or deployment changed.
- TSV receipt SHA-256: 21A613582A0C7B88963FF5BCA79DBA017E8B32139EC22304D87C76F18E9C6D5C. JSON receipt SHA-256: DEEBC723F3499316F6E55C529A9FA80A6570E55C144779F5ABC91D1FE7AED627.
- Exact-linked Fedify SHAs: 408; unmatched inventory SHAs: 91; one inherited review credit remains unlinked. Matrix arithmetic: 2,256 total / 2,166 reviewed / 113 implemented / 90 remaining.
- Next exact-unlinked Fedify candidate: b2007a9585eb80ec36d070c400aebf8994bf7830.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 409 | 11 | 90 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,166** | **113** | **90** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 408 reviewed / 91 unmatched.
## Fedify exact-SHA cross-link batch 31, 2026-12-01 03:20 UTC

- Linked twenty previously unreceipted SHAs to the Fedify 2.4.6 integration merge already reviewed in batch 6. Every SHA passed an ancestor check; no component patch was reopened. The set includes JSON-LD proof/context changes and Fedify-specific type-check, fixture, build, and package tooling. The prior review found no compatible local proof model or tooling path for a separate BE/FE adaptation.
- No product source, tests, build, or deployment changed.
- TSV receipt SHA-256: 9400E90DA0D432A3005D5C71DDC5DE5A1E31D1C96AB8B3E8CF3258A1EBC18545. JSON receipt SHA-256: D52A65E2D066402123A3E8B713637DB3D6AB006656CDB3AF7183BD1067CF355C.
- Exact-linked Fedify SHAs: 428; unmatched inventory SHAs: 71; one inherited review credit remains unlinked. Matrix arithmetic: 2,256 total / 2,186 reviewed / 113 implemented / 70 remaining.
- Next exact-unlinked Fedify candidate: e0ecfe29f023a5ea05a62fb3880cba791460cc23.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 429 | 11 | 70 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,186** | **113** | **70** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 428 reviewed / 71 unmatched.
## Fedify exact-SHA cross-link batch 32, 2026-12-01 03:23 UTC

- Linked twenty previously unreceipted SHAs to the Fedify 2.4.6 integration merge already reviewed in batch 6. The set covers proof transformation, type and build tooling, SVG favicons, changelog work, and the 	oot:attributionDomains vocabulary. The attribution-domain behavior already exists locally: actor extensions preserve remote values, local actors emit their authorized domain, and Manyfold discovery accepts namespaced and unprefixed forms. No new product implementation was needed.
- No product source, tests, build, or deployment changed.
- TSV receipt SHA-256: B270B9389D9F7678B7C977DF2AA233D9D52BA7CED3F284C8A022538FF68164BA. JSON receipt SHA-256: 6A709833208F38BBEA9594D8147E609F985CE04CBDEAAA0D4D4667CAB1E17A23.
- Exact-linked Fedify SHAs: 448; unmatched inventory SHAs: 51; one inherited review credit remains unlinked. Matrix arithmetic: 2,256 total / 2,206 reviewed / 113 implemented / 50 remaining.
- Next exact-unlinked Fedify candidate: 2ade934fcce2f0413918e0025889d68ff35b4af1.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 449 | 11 | 50 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,206** | **113** | **50** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 448 reviewed / 51 unmatched.
## Fedify exact-SHA cross-link batch 33, 2026-12-01 03:25 UTC

- Linked twenty previously unreceipted SHAs to the Fedify 2.4.6 integration merge already reviewed in batch 6. This group includes proof-signing and actor-vocabulary updates, SVG favicon rasterization, and Fedify-specific lint/build tooling. The ttributionDomains vocabulary is already handled by canonical BE actor serialization and Manyfold discovery; the other signature and UI integration contracts have no direct local counterpart.
- No product source, tests, build, or deployment changed.
- TSV receipt SHA-256: AF4726CAEE2EE1B77ED292FB15A7D72BC3FFAD1423269C2A57FFD4C1ED3D2365. JSON receipt SHA-256: D65CBD2A46C3EEDCC847BD95E7E018F01D0BF331EF6D92A94AF52D3445BCD87A.
- Exact-linked Fedify SHAs: 468; unmatched inventory SHAs: 31; one inherited review credit remains unlinked. Matrix arithmetic: 2,256 total / 2,226 reviewed / 113 implemented / 30 remaining.
- Next exact-unlinked Fedify candidate: c1bba8db47ef71f91c3d9c5a47101552d5232c7e.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 469 | 11 | 30 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,226** | **113** | **30** |

Discourse non-ActivityPub remains excluded. Matrix arithmetic includes one inherited Fedify review credit without an exact SHA identity; linked-SHA coverage is 468 reviewed / 31 unmatched.
## Fedify exact-SHA cross-link batch 34, 2026-12-01 03:28 UTC

- Linked twenty more inventory SHAs to the Fedify 2.4.6 integration merge reviewed in batch 6. They cover Fedify's actor-profile lint rule, development and initializer harness reliability, and package/toolchain compatibility. These are not application behaviors with a local BE/FE integration point.
- No product source, tests, build, or deployment changed.
- TSV receipt SHA-256: DAAFE8B317D912F05840D9DD7EC8EE2100BCA2543EA66362EA34E478D59DA2A7. JSON receipt SHA-256: 1432DB001C56E879ACACF50118580C9D0429C6C1C20204BC12D494E076753E43.
- Exact-linked Fedify SHAs: 488; unmatched inventory SHAs: 11; one inherited review credit still lacks an exact identity. Matrix arithmetic: 2,256 total / 2,246 reviewed / 113 implemented / 10 remaining. Exact inventory coverage indicates 11 SHAs still need an explicit linked disposition; the legacy credit may overlap one.
- Next exact-unlinked Fedify candidate: fd10d06daacd0bd6eb40ff8e67a3bc59783fba07.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 489 | 11 | 10 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,246** | **113** | **10** |

Discourse non-ActivityPub remains excluded. Fedify exact coverage is 488 linked / 11 unmatched; the one unlinked inherited credit leaves unique remaining between 10 and 11 until the final exact-SHA reconciliation.
## Fedify inventory closeout, cross-link batch 35, 2026-12-01 03:30 UTC

- Linked the final eleven Fedify inventory SHAs to the 2.4.6 aggregate reviewed in batch 6. All eleven passed ancestry checks. They cover upstream storage/expiry adapters, generated vocabulary cloning, and Deno/Fresh/tooling documentation. No local BE/FE adaptation applies.
- Exact-SHA coverage is now 499 of 499 Fedify inventory rows; unmatched rows: 0. The earlier unlinked legacy review credit is deduplicated at closeout rather than counted as a 500th commit. Fedify is closed at 499 total / 499 reviewed / 11 implemented / 0 remaining.
- No product source, tests, build, or deployment changed in this closeout batch.
- TSV receipt SHA-256: 29A61E03BFBC57080A95936258982CE5189B8E7BB9DBF3F70AC4090B6D70FAC6. JSON receipt SHA-256: 4B610157C8A2749BA2BDCC0AC6BA2D479EF4440955694BF1F36DDE6794F3978C.

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 243 | 243 | 1 | 0 |
| BookWyrm | 126 | 126 | 1 | 0 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 499 | 11 | 0 |
| Gancio | 151 | 151 | 6 | 0 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 395 | 395 | 9 | 0 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,256** | **2,256** | **113** | **0** |

Discourse non-ActivityPub remains excluded. All included project inventories are closed.