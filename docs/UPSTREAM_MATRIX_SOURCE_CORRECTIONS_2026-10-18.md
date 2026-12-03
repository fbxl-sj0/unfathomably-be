# Upstream Matrix Source Corrections - 2026-10-18

This note corrects current source locations discovered while reviewing recent
matrix commits. It supplements, and does not rewrite, the historical
`UPSTREAM_MATRIX_COVERAGE_2026-10-01.csv` snapshot.

## Source locations and current heads

- **WAFRN:** the former GitHub repository is archived and directs users to
  [`wafrn/wafrn` on Codeberg](https://codeberg.org/wafrn/wafrn). The current
  head checked on 2026-10-18 was
  [`0e1d009ac19f`](https://codeberg.org/wafrn/wafrn/commit/0e1d009ac19ffc6a3d81560d7c8567eeb1f86847),
  an October 17 CSS fix for the Woot presentation. This commit does not change
  federation behavior.
- **Gancio:** the current project source is
  [`les/gancio` on Framagit](https://framagit.org/les/gancio). The current
  head checked on 2026-10-18 was
  [`79765258b1bd`](https://framagit.org/les/gancio/-/commit/79765258b1bd7989a701944a6c8df2b283e2c74f),
  which computes the application actor ID at request time. Recent federated
  event changes also make remote-origin events read-only and accept nullable,
  coercible location coordinates. The corresponding local event and location
  paths were reviewed; no concrete behavioral gap was established for this
  pass.
- **Mitra:** the current source is
  [`silverpill/mitra` on Codeberg](https://codeberg.org/silverpill/mitra). Its
  October 16 head changes the NodeInfo software name for a Forgejo probe. This
  is intentionally not copied: Unfathomably should use observed protocol
  capabilities rather than infer behavior from a software-name string.
- **Vervis:** the ForgeFed project identifies Vervis as its reference
  implementation and links the Codeberg mirror at
  [`ForgeFed/Vervis`](https://codeberg.org/ForgeFed/Vervis). The latest mirror
  head checked on 2026-10-18 is from June 2025; no newer 2026 commit was
  available to review.

## Commit applicability notes

- **XWiki ActivityPub 1.7.12:** the September 24, 2026 changes require
  ActivityStreams date values to serialize as ISO-8601 strings and require
  HTTP-signature `keyId` to identify the actor's advertised public key. Local
  ActivityPub builders already serialize timestamps explicitly as ISO-8601;
  no timestamp patch was needed. The key-ID behavior remains covered by the
  existing signature compatibility path, so no duplicate change was selected.
- **Gancio:** its recent numeric-string coordinate coercion is already
  compatible with the local nullable numeric location fields. Its event
  ownership and application-ID changes are specific to Gancio's event UI and
  actor lifecycle rather than a demonstrated local federation defect.
- **WAFRN:** the checked latest change is CSS-only. The archived GitHub pointer
  should not be used as the current source head in future audits.

## Additional recent matrix heads reviewed

- **GoToSocial:** the October 14 search change
  ([49d891062d746a17654f364b3b914b72bd393104](https://codeberg.org/superseriousbusiness/gotosocial/commit/49d891062d746a17654f364b3b914b72bd393104))
  adds composable status-query operators and preserves quoted phrases. The
  selected local port implements operators that map cleanly to ActivityPub
  status data: is:reply, is:notreply, is:sensitive, is:notsensitive,
  has:media, has:nomedia, has:poll, and has:nopoll.
- **Hubzilla core:** the October 15 group-root change
  ([90abe130676baba73e34c8c3bccd082e9b688a5a](https://framagit.org/hubzilla/core/-/commit/90abe130676baba73e34c8c3bccd082e9b688a5a))
  filters on parent identity rather than a fixed verb list. Local group
  timelines already apply the discussion-root restriction before fetching,
  so no duplicate change was selected.
- **Hubzilla addons:** the September 8 malformed-recipient change
  ([d8d774098c61af126df4d29564555033b6749a23](https://framagit.org/hubzilla/addons/-/commit/d8d774098c61af126df4d29564555033b6749a23))
  skips non-string recipients at the publisher boundary. Existing local
  recipient normalization already rejects malformed targets before delivery,
  so no second guard was added.
- **Castling.club:** the June 9 head
  ([9425d14be5c78941fbb4d5efecda6ee4dff34eb9](https://codeberg.org/castling-club/castling.club/commit/9425d14be5c78941fbb4d5efecda6ee4dff34eb9))
  is a dependency/toolchain refresh, not a portable chess or federation
  behavior change.
- **Flohmarkt:** the September 10 head
  ([87ac2c47de3eb2152b48bad1cb87e8b259c3d446](https://codeberg.org/flohmarkt/flohmarkt/commit/87ac2c47de3eb2152b48bad1cb87e8b259c3d446))
  preserves the tag-cloud element for dynamically added tags. This is specific
  to Flohmarkt's client-side tag UI; no corresponding local workflow defect
  was established.
- **ActivityPods:** the October 15 direct-message notification change
  ([3a65fa06d3ade9806569d4383d78a1f7e911bcb3](https://github.com/ActivityPods/ActivityPods/commit/3a65fa06d3ade9806569d4383d78a1f7e911bcb3))
  uses an object's Link URL when available. Its notification and Link
  semantics do not map directly to the current local notification contract.
- **Bonfire:** the October 18 head
  ([76b19c84ebef93a7af73b3d90e9b850d4c6fbbe8](https://github.com/bonfire-networks/bonfire-app/commit/76b19c84ebef93a7af73b3d90e9b850d4c6fbbe8))
  updates versions and dependency locks only.
- **Ibis:** the October 16 head
  ([4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5](https://github.com/ibis-social/ibis/commit/4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5))
  moves documentation into the repository.
- **Loops:** the reviewed October 16 merge
  ([95e67c9b257f59f4c4a8a0af6ac82ef86e05ccfd](https://github.com/LoopsSocial/loops/commit/95e67c9b257f59f4c4a8a0af6ac82ef86e05ccfd))
  includes a PostCSS dependency update only.
- **WordPress ActivityPub:** the October 18 head
  ([6e1a605267cfd108d68dc2f8714668386dd3f234](https://github.com/Automattic/wordpress-activitypub/commit/6e1a605267cfd108d68dc2f8714668386dd3f234))
  changes rewrite and content-filter behavior that depends on WordPress hooks,
  not a demonstrated local ActivityPub routing gap.
- **PeerTube:** the October 16 head
  ([1e499b13d1ef16d1be2b2707b3e09f750764c43f](https://github.com/Chocobozzz/PeerTube/commit/1e499b13d1ef16d1be2b2707b3e09f750764c43f))
  is translation-only.
- **Mbin:** the October 12 head
  ([9597a5d3685e0e79e538a61fb0b69816da9c852a](https://github.com/MbinOrg/mbin/commit/9597a5d3685e0e79e538a61fb0b69816da9c852a))
  adjusts shared layout and notification-test hooks, with no protocol behavior
  to port.
- **snac2:** the October 17 head
  ([0c4f33b24c41fe38a5fb8ace5f72faac36577590](https://codeberg.org/grunfink/snac2/commit/0c4f33b24c41fe38a5fb8ace5f72faac36577590))
  is release-note-only.

## Selected implementation and limits

The GoToSocial-inspired status filters are exposed through the existing search
query, applied in SQL before database pagination, and also sent to Meilisearch
and rechecked against database results. Meilisearch indexing setup now marks
the corresponding fields filterable; running the existing index task refreshes
their values. Regression cases were added but were not run in this pass. No
build or deployment was performed.

The matrix behavior denominator remains 52. FediGroups is included as a
hosted service-behavior lane: its public documentation describes a group bot
that redistributes public posts mentioning a group to its followers, but its
server implementation source is not verified. Do not map it to an unrelated
repository or count it as a distinct server implementation. A federation
directory currently reports the host as Mastodon, but this has not been
confirmed from the instance's own NodeInfo endpoint.

Owncast reconciliation is complete. Canonical BE and workspace copies of the
Owncast smoke and workflow-browser files match; the remaining wide-runner
difference is broader canonical lane coverage (`activityrelay` and
`smithereen`), not an Owncast allowlist difference. Keep the canonical BE
runner authoritative.

Misskey PR [#17941](https://github.com/misskey-dev/misskey/pull/17941), merged
September 29, fixes outbound ActivityPub HTTP signatures that omitted query
strings from `(request-target)` and preserves an explicitly empty query
delimiter. Canonical BE already includes URI query strings when signing inbox
deliveries and remote object fetches; object-fetch tests cover both a non-empty
query and an empty trailing `?`. Added matching empty-query regression coverage
for inbox delivery. No signer behavior change was needed.

## Current-head review: Bonfire and Forgejo (2026-10-18)

### Bonfire
- Reviewed the current Bonfire application release/dependency update (`76b19c84ebef93a7af73b3d90e9b850d4c6fbbe8`), the ActivityPub context/config change (`30ede37d5faee0db792ede9edb74af22e3d56c86`), and the corresponding ActivityPub dependency change (`d1a48aceaaa9bdbc6b612fe1cf4667b849ab3521`). The dependency classifies `narrower` as a singleton collection; Bonfire maps it to `skos:narrower`.
- Reviewed the updated `bonfire_classify` dependency (`14877eb4e2631007b9409c99c014d0d3f7649095`) and its group collection tests. A Group advertises a `narrower` collection of direct child topics and subgroups, but the served collection filters out children that are not visible. Unfathomably currently has no explicit group hierarchy relation in its local group model or actor renderer. Do not add the alias or an empty collection alone: a real port needs a persisted parent-child relation, visibility-aware collection resolution, and tests that prove private children are never disclosed.
- Bonfire also repairs member-follow grants for topics in members-only groups and snapshots external followers before reversible group archive/Delete. These rely on Bonfire boundary/category lifecycle semantics and are not copied as a generic ActivityPub change. The follower-snapshot ordering remains a useful review signal for our local group deletion path, but no defect is claimed from this peer commit alone.
- Reviewed the new Bonfire thread-pin permission UI and batched permission preload. Unfathomably has no equivalent thread-pin action to gate, so there is no direct FE port.

### Forgejo
- Correct canonical Forgejo source: `https://codeberg.org/forgejo/forgejo`, default branch `forgejo`. The Forgejo GitHub organization directs users to Codeberg; the former GitHub `forgejo/forgejo` API path returns 404. Keep `UPSTREAM_MATRIX_COVERAGE_2026-10-01.csv` as the dated historical snapshot; use Codeberg for current head review.
- Reviewed the merged October 18 toast-module TypeScript migration (`0475ce4868b9110dd69c7e4a4f24d37ff5fd1e10`, PR #14890). Its typed severity wrappers make the removed fallback for an undefined severity redundant. Unfathomably FE already uses TypeScript and has a different toast implementation, so no behavior change is applicable.
- Reviewed Forgejo PR #14901 (`b00a6fc9a7f158b978b5c78f0ab6f1998f3482ae`): mirror pushes may request deletion of internal `refs/pull/.../head` refs. Forgejo ignores those deletion requests for authorized or already-written pushes so unrelated mirrored refs can complete, while preserving a forbidden response for unauthorized writes. This concerns Forgejo's Git/AGit mirror internals, not ActivityPub or Unfathomably's current federation path; do not port it.
## Mobilizon current-source review (2026-10-18)

Canonical source is [kaihuri/mobilizon on Framagit](https://framagit.org/kaihuri/mobilizon), branch `main`; the October 1 coverage CSV's GitHub-style locator is historical and is not the current source authority. Reviewed the branch head and the five newest commits available during this pass: `f2590486`, `1bf5107a`, `b00757c2`, `121ee2b7`, and `ff6cf4a0`.

- `f2590486` only advances the release candidate version and matching UI fixtures.
- `121ee2b7` is dependency lockfile/package metadata churn; it contains no application behavior to transplant.
- `1bf5107a` pins `tz_world` to the previously used 2.3.0 version and changes the Mastodon actor fixture's unavailable icon/header URLs to null. It contains no runtime actor/media repair.
- `b00757c2` increases the timeout and adds five delayed retries to Mobilizon's full remote-media download client. This is not equivalent to Unfathomably's streaming media proxy: the latter has bounded preview probes, per-origin serialization/cooldown, and a failed-response cache. Copying five inline retries into the user-facing stream path would increase latency and remote load; no source change is justified by this patch alone.
- `ff6cf4a0` corrects a destructive migration by retaining the ActivityPub `todos_url` actor field while still dropping obsolete local todo tables. This is a useful compatibility lesson, but Unfathomably has no TODO-list feature or `todos_url` handling. Adding an unimplemented actor property or feature is not justified. Exact-string source search found no TODO-list implementation to repair.

Disposition: reviewed the current upstream patch set; no safe, concrete BE/FE behavior change is warranted from these commits. Keep the dated coverage CSV intact and use this correction record as the current source locator and patch disposition.
## Fedify and Ghost ActivityPub current-source review (2026-10-18)

### Fedify

Current source: [fedify-dev/fedify](https://github.com/fedify-dev/fedify), branch `main`; head `756933d07ed00530bfadf73e176563dcdeb4a7ed` (2026-10-17). Reviewed the merged inbox-authentication work, including commits `ae36326a`, `ec55aa22`, and the #1299 merge, plus the current release notes.

- Fedify now keeps authenticated-principal evidence separate from the activity's declared actor, supports actorless FEP-7aa9 `FeatureRequest` only behind explicit listener opt-in and authorization, snapshots the authenticated JSON-LD interpretation for queued work, and falls back to inline processing when queue message-size limits would be exceeded.
- Unfathomably already handles actorless FeatureRequest only from a verified direct HTTP signer, binds its activity ID to that signer's origin, checks the requester-owned collection, and has rejection coverage for cross-origin IDs and wrong collection ownership. The local DataIntegrityProof verifier also deliberately does not dereference arbitrary JSON-LD contexts, so Fedify's remote-context TOCTOU fix is not a direct patch match.
- Queue-size fallback and exact idempotency-strategy parity remain open comparisons; this review does not claim they are already equivalent. They need to be checked against the complete Oban enqueue/body-size path before any change is selected.
- Fedify's WebFinger diagnostic result categories are useful observability guidance, but no return-type or logging change was made in this pass.

### Ghost ActivityPub

The ActivityPub adapter is the relevant source, not Ghost core: [TryGhost/ActivityPub](https://github.com/TryGhost/ActivityPub). Its latest head at review time was `102cd300ec1b` (2026-10-15, automation-only). Reviewed the recent functional patches `5ca756436a3f` (outbound Move), `5aa297272136` (IRI references for actor/object), `7291ab1bbaef` (Update ownership), `45bb68e91567` (Ghost staff-token JWKS rotation), `f8a8233219f9` (account AP ID), and `a13451005deb` (custom-handle discovery/moderation).

- Ghost's actor-host plus WebFinger-handle domain-block behavior is already implemented locally: `User.blocks_domain?/2` checks both hosts, and home timeline filtering checks the Activity actor and original object actor against blocked domains and the stored actor nickname. No duplicate account column or filter was added.
- Ghost's staff identity-token JWKS rotation is a Ghost admin API concern, not ActivityPub delivery-key rotation; it does not apply to our remote actor signing-key history.
- The Move, IRI-serialization, and Update-ownership changes require direct wire comparison with our existing local ActivityPub handling and smoke lane before being called complete. No representation change was made solely from this review; embedded-vs-IRI compatibility is peer-sensitive.

Disposition: source boundaries and several local equivalents are reconciled. Fedify queue limits/idempotency and Ghost wire-level Move/Update comparisons remain explicit open checks. No source behavior changed in this review section.
## WordPress ActivityPub and BookWyrm current-source review (2026-10-18)

### WordPress ActivityPub

Current source: [Automattic/wordpress-activitypub](https://github.com/Automattic/wordpress-activitypub), branch `develop`; head `6e1a605267cf` (2026-10-18). Reviewed the current rewrite/excerpt patch and recent commits `b9ba47b1b029` (FeatureRequest ownership), `901b67e0444f` (handle host path parsing), `1092ffbf5538` (internationalized handles), and `cbe134209a48` (QuoteRequest ownership).

- FeatureRequest approval is limited to the requester's own fetched collection. Unfathomably's `FeatureAuthorization` fetches the collection by ID and requires that its exact ID and sole `attributedTo` match the requester.
- QuoteRequest approval is limited to the requester's own quoted object. Unfathomably's `QuoteRequestValidator` fetches the instrument and target, verifies the instrument is owned by the activity actor, binds its quote URL to the target, and checks the target author is addressed.
- Path-suffixed and internationalized handle parsing are already accounted for by the local WebFinger host normalization and IDNA paths.
- The newest rewrite/excerpt changes were reviewed, but no code change was selected: the rewrite rule is framework-specific and the excerpt behavior needs a separate local summary-rendering audit before any port.

### BookWyrm

Current source: [bookwyrm-social/bookwyrm](https://github.com/bookwyrm-social/bookwyrm), branch `main`; head `67adbe9d5a98` (2026-10-18). Reviewed the recent rating/review filter, edition-rank dedupe suppression, last-editor attribution, dedicated deduplication queue, and BNF/LibraryThing identifier changes (`7761705c78ec`, `570ea6809101`, `f57a3e400b99`, `5ed74d186990`, `e6f9e97d42e6`).

- Rating and text-review activities are separately discoverable and filterable in Unfathomably: the BE exposes `review` and `rating` filters, and the FE renders only the kinds advertised by the BE.
- The catalogue already carries BNF and LibraryThing identifiers, exposes `lastEditedBy` in ActivityPub metadata, and the FE editor exposes the external identifiers.
- BookWyrm's edition-rank-only duplicate-scan suppression and dedicated Celery dedupe queue are specific to its mergeable Django catalogue jobs. No equivalent local queue change was justified by this patch review.
- The current targeted FE catalogue editor paths do not establish whether `lastEditedBy` is presented to readers; this remains a user-facing attribution check, not a claimed completed parity item.

Disposition: these upstream changes confirm several existing local capabilities rather than expose a safe missing code patch. The source inventory and patch dispositions are recorded here; no BE/FE behavior changed, so no changelog entry or deployment is implied.
## NeoDB, Wanderer, and Flohmarkt current-source review (2026-10-18)

- **NeoDB:** current `main` head is `5a6fd10bd628707299cfefbab74d55f4c6faaadd`; the Oct 16 dependency update is `0f942e94ae9d882e0760aafadfb156d73a5a6f2f`. Reviewed the Oct 7 security bundle `c5cab367154d240a227b254b4a7baeaf2830731b`, which covers ActivityPub ownership, HTML sanitization, SSRF-safe remote fetches, visibility, uploads, and regressions. The BE already has corresponding authorization/origin checks, URL-fetch safety, HTML sanitization, upload validation, and private-envelope visibility guards. The bundle's exact UI/service wiring is Takahe/NeoDB-specific and was not transplanted wholesale.
- NeoDB's test for hiding inaccessible ancestors from an otherwise public thread is a useful gap in our regression matrix. Added a focused StatusView contract test that passes a private ancestor into a public reply context and asserts it is not rendered. The implementation already filters status rendering by viewer visibility; this adds coverage, not a claimed runtime behavior change.
- NeoDB's Mastodon streaming addition runs as an optional separate ASGI service and is disabled by default. Its deployment topology does not map directly to the BE's existing streaming architecture, so no streaming code was copied.
- **Wanderer:** current `dev` head is `298d3369354862d96bd1f769880a047ca90e2b2e`. Reviewed `0f29311ce049079284965f72432aaf3b25ff08b7` (retain one-element photo/GPX/avatar attachment arrays on output and accept bare attachment objects on input) and `319a6d4151227d33616dfeec50145661d713c922` (log verified inbox processing and notification-mail failures without changing the HTTP acknowledgement contract). The BE already normalizes singleton attachment maps to arrays in `Transmogrifier.fix_attachments/1`, with dedicated unit tests. Wanderer's post-ack logging is PocketBase-specific; our inbound ActivityPub work is queued through ReceiverWorker/Oban with retry and terminal-error classification, so its response behavior is not copied.
- **Flohmarkt:** current `master` head is `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (Sep 10). Reviewed that item-tag update fix and preceding `66d6025ecfdc92292cfd31e486185fee9087241c` undefined-variable fix. These repair Flohmarkt's own `update_item()` UI path and do not transfer to our marketplace actor/API implementation. Existing local marketplace federation and frontend listing workflows remain the applicable integration surface; no FE change was indicated by these commits.
- This pass adds three source-specific dispositions, but no reliable matrix-wide patch-review numerator is reconstructed. The 52 behavior-lane checkpoint and 53-entry source census remain authoritative; do not infer completed reviews from resolved heads. This is not full compatibility qualification.
- The focused regression file did not execute on this Windows host. Native compilation first lacked `uname`; the path-safe retry reached the existing `:majic` dependency and stopped because `arpa/inet.h` is unavailable. WSL is not installed. The new regression remains unqualified, and no deployment was performed.
