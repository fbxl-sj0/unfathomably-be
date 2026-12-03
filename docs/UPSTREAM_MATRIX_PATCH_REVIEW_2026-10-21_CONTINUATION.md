# Upstream matrix review continuation, 2026-10-21

This is a patch-level continuation, not a completion claim for the matrix.
Refs below were fetched from their upstream commit APIs during this review.

## snac2

- Current `master`: `b987757ecfdba0346a4f3b80c6f19175ead8d916`.
- Reviewed the recent PeerTube attachment sequence: `a15da19cd0f91160e5ea8f620f03f8872db4c349` adds a `video/mp4` `href` fallback, `7d3f1508cf50ea207f4a51ccbf667987d755d670` adds a string guard, and the current head removes that fallback because it was worse. Do not reintroduce the reverted behavior. Existing Unfathomably PeerTube fixtures cover the mpegURL-only and video/mp4 URL/href forms.
- Reviewed self-quoting commits `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` and `7c36898eb20484149627fd31bd8b05aebad342d9`. They add a snac-specific `RE:` body syntax and require the referenced object to belong to the posting actor. Unfathomably already has native quote composition and ActivityPub quote metadata; no hidden body-text command is added.
- `406e35f00fdbb722fa1198efcf73bc8d304efc03` updates the manual, `83987aa49af9fa461439904b6d781c11bf8b7856` changes the development version, and `0c4f33b24c41fe38a5fb8ace5f72faac36577590` updates release notes. No additional runtime change selected.

## Streams

- Current refs: `release` `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`; `dev` `d7cf0472b7fef9052600d6f20ed8822c2dc51735`.
- Reviewed `d7cf0472` array-valued verb/object mapping, `9f29a244418277eece8c87f813babb1648c39728` stream redirect loop breakers, `2ad155be6b7f142df740d5665cbba25cdde9c798` content-source/rendering changes, and `ea4959137e17921cdaac5840efe31a02bb4bf7dc` Friendica BBCode list normalization. They change Streams' PHP/Zot storage and rendering contracts; selecting the first element of arbitrary AP arrays or changing source-format semantics has no demonstrated safe local equivalent.
- Reviewed `5e4545f7a37fb3edba4458befb1ed6a1793291e7` group-delivery identity and related-item behavior, plus `e14621373cb16fc0c0dc1db6a0cf4721ece9aac5` and `a21953d6d4a4231300ce0582b20f57f28acadb64` ActivityStreams object-storage work. These are tied to Streams' channel/outbox identifiers and mixed string/array storage. Its Data Integrity v2 context is already covered by local proof verification fixtures and the prior Streams context review; no duplicate patch selected.
- Release/version commits are metadata only. No source change selected from this Streams slice.

## BookWyrm

- Current `main`: `45c86b12d3475e1a0a52ccd25d40b1973a41f367`.
- Reviewed PRs #4225 (`0311933ce2bbae7a6c77f8bf6f6e8d2ac0eae4b0`) for list search, #4223 (`61ab7b8cbe070c61d38fed8761b8d3ece9d5a0e9`) for communal-list filters, #4240 (`482eb84a119d518d365abf69b39b2aea40b5670f`) for per-user rating aggregation, and #4244 (`158bfdb9cc7222475631ca25c72616fbde3f6961`) for server-rendered status deletion redirects.
- The local personal Books library already provides title search, shelf filters, and sorting in the FE. The other changes depend on BookWyrm's communal-list and rating models or its server-rendered page flow; no API-equivalent implementation is inferred from them.

## Bonfire

- Current sampled head: `83910578d155566bd6f57689cbe4c0bd0b29ae9b`; adjacent reviewed changes include release/dependency commits `3a42243468826b4de7373ec6933a1aeef315446a`, `cafbb23cffbe4dcbf40a391afff658e312c536a1`, and `2e567a0681fd98758d5bb86cca97ff79fcda51db`, plus `8f4159527f57224388cf981f0ea25678bc5cdffe`.
- The current head is localization-only; release/dependency commits are not protocol changes. The email-link grace setting in `8f415952` was compared with local flows: confirmation GET is idempotent after confirmation, and password-reset GET renders the form without consuming the token. No analogous one-time-link lockout was found. Bonfire's email magic-sign-in path has no direct local equivalent.

## Manyfold: eMudhra trust-store remediation

- Current sampled head `16887d2bc5c0a6eabe43aeaa17cc7a879f54b197` includes certificate-package minimum `413231ecf6f5fded76bcc5aee939624972bdf6d1` and ImageMagick package updates `120915bbd8e15faca2fe0ef19bf4e4d5e1335821`.
- Manyfold pins a minimum CA package in its Alpine image. Ubuntu's 22.04 remediation is `ca-certificates` `20260816ubuntu0.22.04.1`; its security notice removes trust anchors that could validate chains to the compromised eMudhra intermediates.
- Unfathomably already installs `ca-certificates` in both Docker stages and separately blocks the eight compromised eMudhra SPKI keys in outbound TLS. Added a `dpkg --compare-versions` minimum check to both Ubuntu stages so a stale package index cannot silently produce an image without the system-trust-store remediation. This complements, and does not replace, the existing SPKI blocklist.
- No Docker build or test was run in this review slice. The source change is unqualified and not deployed.

## Remaining scope

- This file records only the exact projects and patches above. It does not close the 52 behavior lanes, the historical commit window, or the overlapping Native API/UI review queue.
- Mobilizon's GitHub API lookup returned 404 for the matrix's recorded `mobilizon/mobilizon` path; resolve its canonical upstream repository before dispositioning that lane.

## Discourse current-head follow-up: security and permalink behavior

Reviewed official Discourse commits `3d9c0f69102ca88a524620e0fe0e56ff0514345e`, `f5a4509c234b4291481b49ca6e55541c1f3a4968`, and `02e1115201f01cf33427b1adec96674e8010bb2b`.

- Hidden-revision authorization: Discourse's raw-revision endpoint now checks visibility for the requested revision number, not merely the post. This is specific to Discourse's individually hidden forum edit revisions. Unfathomably's ActivityPub/Mastodon status history does not expose the same hidden-per-revision model; local tests already cover removal of history when a reported status is deleted. No analogous raw-revision endpoint was found in the scanned BE API surface, so no endpoint or permission model was added.
- Group flair upload ownership: Discourse validates the caller's ownership of an upload ID when setting group flair. The reviewed local BE group surface does not expose the corresponding upload-ID group-flair operation. Existing media attachment ownership protections remain the applicable control; no speculative group upload API was added.
- Permalink consistency: Discourse centralizes permalink resolution across SPA and full-page navigation, including hidden/deleted-topic authorization. This is forum-specific slug resolution and does not represent ActivityPub behavior. No direct port was justified by this commit alone; existing FE navigation/error work remains separate.

Disposition: three commits reviewed; no additional code change warranted. No new tests were run for this disposition.

## Mobilizon and Forgejo current-head follow-up

Resolved the Mobilizon source to `framasoft/mobilizon`'s maintained Framagit project (`kaihuri/mobilizon`); the official installation documentation points there. Reviewed these commits:

- `1bf5107a027066fddb4117c60fd5850c643ae2fb`: dependency/check tooling adjustments and removal of dead remote avatar/header URLs from a fixture after missing media caused timeouts. The diff does not identify an equivalent local fixture or a protocol behavior to copy.
- `b00757c22341e829270de39673cc4df52e7b1c20`: raises the media downloader timeout and adds five retries with a fixed delay. Not ported: that broad policy can occupy workers and amplify slow or failing remote hosts; our queues use bounded job behavior and targeted retries/cancellation, so any media-specific change must be justified against a concrete failure class.
- `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4`: preserves the actor's `todos_url` while removing obsolete todo tables. This confirms protocol-discovery fields may remain important even when a local feature/storage subsystem is removed. No matching local schema migration was in scope, and no field was removed or added based on this commit alone.

Forgejo's current Codeberg head was checked through `2026-10-22`: reviewed the newest integration-test stability commit `ab174f856a30864668f0d3446e3b61c9f3103f98`, release/tag page performance commit `15a11ee292579645fa94a8b8ac80c382da416e89`, review-thread API feature `1004f488c2849555dd5bce7007b32979e36e6043`, invite locale fix `b389890bcdb4460cfc974d78f24fc1ab138eb8cf`, and dependency update `203e5bc6ef6f8fcdb9e279a5c8249a48a3493340`. These are Forgejo product/API maintenance, not ActivityPub/ForgeFed behavior; no direct port identified. Forgejo remains an experimental monitored lane, not a proven ForgeFed integration.

Disposition: eight Mobilizon/Forgejo commits reviewed across these two lanes; no additional source change warranted. No tests were run.

## Additional latest-head signals: GoToSocial, Friendica, Lemmy, Pixelfed, Hubzilla, Gancio

- GoToSocial `311cecaeb6e302509c847d20e21185a7ec41d28d` checks that status/account URI, canonical ID/URL, initial dereference URI, and `attributedTo` share a host after punycode normalization. This is a concrete integrity guard. No code was changed: applying it globally could reject valid proxy/alias/cross-origin ActivityPub references, and the exact local dereference boundary must be checked before choosing a narrower invariant. Codeberg's commit patch was retrieved directly after its API/web views failed.
- Friendica `c4ba51954cc57c3c8f0b38f037f5ffb0d7e27912` accounts for a second full bitmap during GD image rotation/scaling, not just decode. This is a peak-memory safety lesson; it is not a direct port because Friendica uses GD and the local image decoder/transform path needs a focused resource-bound review before changing accepted media.
- Lemmy `c863b1605468662a3aaeae966e57447f9c90c35a` replaces a PostgreSQL TLS verifier that accepted every certificate with trusted root certificates. High-priority local security comparison remains open: do not alter database connection behavior until the deployed BE's TLS mode and CA chain are established.
- Pixelfed's current staging feed through `2026-10-21` contains release and lock-file maintenance at the head; no federation behavior surfaced in the inspected entries.
- Hubzilla `9864fcba4933d015a4ee225de4414791c1097556` fixes item hydration so all successful item types retain their item object while only post items enter the object cache/listener side effects. This is an internal Hubzilla item pipeline distinction; no equivalent defect was established here.
- Gancio `39df056da13810450ef2a212ae7444ccf452dccf` corrects ORM inverse association/foreign-key declarations for ActivityPub users and resources. No Sequelize-style local ORM association exists to port. Its event-private-metadata feature is an internal importer/plugin contract and not an ActivityPub requirement.

Status: these are recorded as dispositions or explicit pending local comparisons, not as completed implementation. The current GitHub API rate limit affected subsequent API reads; direct patch feeds were used where available. No tests/build/deploy were performed.

### Lemmy PostgreSQL TLS finding closed against current BE dependency

The canonical BE lockfile pins Postgrex `0.22.4`; the Repo config passes `DATABASE_URL` to the normal Repo options and contains no custom accept-any certificate verifier. Postgrex's current docs state that `ssl: true` uses peer certificate and hostname verification. Therefore Lemmy's custom Rust `NoCertVerifier` defect has no direct local counterpart at this dependency version, and no source patch is warranted. An operator explicitly overriding TLS options remains a deployment configuration risk, not behavior introduced by this commit. Evidence: Postgrex docs at https://postgrex.hexdocs.pm/Postgrex.html and the locally inspected lock/config entries.

## Fedify, Ghost, Takahē, and Flohmarkt latest-head follow-up

- Fedify `ae36326a317b3782fcc80497610dadcbecab9ffe` fixes replayability accounting for JSON-LD contexts introduced through a context document's HTTP `Link` header and resolves relative context references against the requested URI. This is a small, concrete linked-context cache correctness fix.
- Fedify merge head `756933d07ed00530bfadf73e176563dcdeb4a7ed` includes a much larger inbox-authentication design (PR #1299), including authenticated actorless FeatureRequest support and a request-scoped JSON-LD context snapshot carried into queued workers/retries. This is highly relevant to secure embedded-LD-signature processing because it binds verification and dispatch to one interpretation of mutable remote contexts. It remains the highest-priority local comparison; no code was changed because the patch spans inbox authentication, replay, queue, and signature boundaries and needs an exact local flow review.
- Ghost `11af3e13fdd310492ec6988585f2ed64be7a54ed` updates callers to a typed password-reset security API and tests reset-token invalidation when the stored password hash changes. Package/API churn itself is not portable; the invalidation invariant is a valuable pending comparison for local reset-token semantics.
- Takahē's public `main` commit feed currently ends at `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` from 2024-08-28. No newer commit was available on that branch feed to review.
- The guessed GitHub Flohmarkt URL was unavailable; that lane's canonical source/ref remains unresolved and is not counted as reviewed.

These findings are evidence-backed candidates/open comparisons, not implemented fixes. No tests/build/deploy were performed.

## Wanderer and Flohmarkt latest commits

Resolved Flohmarkt's canonical upstream to `https://codeberg.org/flohmarkt/flohmarkt`; its current `master` head is `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (2026-09-10). The latest commits fix a missing tag-cloud DOM element during tag updates and an undefined variable; the following visible commits are mostly admin/UI changes. No direct protocol change to port.

Reviewed Wanderer `dev` commits:

- `0f29311ce049079284965f72432aaf3b25ff08b7` keeps single GPX/photo/avatar attachments serialized as arrays and accepts legacy bare attachment objects on import. This is a strong compatibility pattern, but no local serialization defect was established in this pass.
- `319a6d4151227d33616dfeec50145661d713c922` logs verified inbox-processing failures while preserving the success acknowledgement; notification email failures are logged separately from an activity that was already applied. This is relevant to federation diagnostics and retry/ack semantics; local call ordering requires a focused comparison.
- `40f85a12dc73d51f9b646a5548e3ec97799e7c0c` suppresses federation of comments on private trails and migrates old Create/Update comment activities out of the public outbox. This is a concrete privacy audit item for local private Worlds/reply workflows, especially when replies mention remote users. No migration was added until local storage and outbox visibility are proven equivalent.
- `6a5c578ca3441233800cb333c16e0b98f1a81a04` bounds plugin reference lookups and enforces sync limits; this supports the project's resource-bounded design but needs a local hot-path match before porting.

Status: these are current-head commit reviews with explicit follow-ups, not a completed all-matrix audit. No tests/build/deploy performed.
