# Upstream matrix audit progress

This status supersedes the earlier count in `UPSTREAM_MATRIX_AUDIT_2026-10-21.md`.

## Exact-review reconciliation and remaining workload - 2026-10-21

- Use 49/50 for exact current-head patch reviews: the Iceshrimp-JS patch diff
  remains inaccessible at its source host. The work queue's 50/50 figure is a
  broader head-disposition count, not proof that all 50 code diffs were read.
  Do not repeat any closed lane merely to reconcile that denominator.
- Four focused source qualifications remain from the current-head batch:
  account-migration failure sanitization, plain-text ActivityStreams `name`,
  attachment-cleanup query coverage, and FE native-world deletion navigation.
  The Lemmy downvote-policy regression is an additional unqualified BE repair.
  Misskey's byte-budget helper passed 6/6, but full queue/transport behavior is
  a separate unqualified end-to-end item.
- Historical inventory: 1,412 repository/SHA identities, with 806 closed,
  96 open, 271 pending, and 239 in other classifications. The 1,404 absent
  exact-reference joins are a receipt-link gap, not 1,404 confirmed unreviewed
  commits. Review the 96 open records, disposition the 271 pending records,
  and clarify the 239 other records as separate tasks.
- Independent stale queues remain non-additive: Mastodon 2026-10-14..21 has
  110 observed commits, 38 exact-SHA dispositions, and 72 receipt-unmatched;
  another snapshot says 122 observed versus 103 ledger rows and needs SHA
  reconciliation. Mastodon 2025 has 113/119 entries marked open, and Native
  API/UI has 206 stale candidates. None of those counts is a confirmed defect
  total.
- Current material repair: moderator credential-reset authorization now
  covers reset-link retrieval, peer-moderator edits, and atomic batch checks.
  Regression tests and changelog are added; qualification is pending.

## Current count, reconciled 2026-10-21

- Compatibility inventory: 53 entries; 52 behavior lanes, 51 source-backed,
  and one FediGroups behavior-only lane.
- Current heads have been obtained for 50 of the 51 source-backed lanes. The
  microblog.pub SourceHut source is known, but its mirror was last synchronized
  on 2026-10-09, so current freshness remains unverified.
- Exact latest-head patch reviews: 49/50. Iceshrimp.NET's current `dev` head
  was reviewed against its parent. The remaining Iceshrimp-JS `dev` head is
  `1aac2e5b620e188ee86ed1d090a390f55b06c82c`; its release notes were screened,
  but Forgejo returns a sign-in page for the patch and compare endpoints, so
  its exact code diff remains unreviewed.
- The local image metadata cap derived from the Iceshrimp-JS release notes is
  implemented and its two focused Python tests pass. The full Python driver
  suite reports 8/10 on Windows; its two failures require POSIX `resource` or
  symlink privileges. BE integration tests remain unqualified here because
  `majic` requires POSIX headers.
- The Mastodon rolling window 2026-10-14 through 2026-10-21 contains 110
  commits, with 38 exact-SHA dispositions and 72 receipt-unmatched. This is a
  separate scope from the 50 latest repository heads and must not be combined
  with the older 122-observed/103-ledger snapshot without SHA-level window
  reconciliation.
- Historical counts remain 1,412 identities: 806 closed, 96 open, 271
  pending, and 239 other. These are disposition categories, not a defect count.

The older `29/50`, `21/50`, and `23/50` values below are historical checkpoints
and are superseded by the reconciled current count above.

Three inventory rows are outside the 50-patch denominator: one previously
settled lane intentionally not reopened, FediGroups behavior-only coverage, and
microblog.pub whose SourceHut identity is unresolved.

## Reviews completed in this batch

| Project | Current commit | Disposition |
| --- | --- | --- |
| Mobilizon | `f2590486f6ee056f01fa05412a16f9a08c65357e` | Release version and matching test snapshot updates only. |
| Forgejo | `ea9ae1e174ac290febcd92f57e7a28ccb58262d0` | Git LFS pointer-aware source-hosting diffs and raw-file links; no applicable ActivityPub behavior. |
| Funkwhale | `6c6cb60a28adc25d30354f8eabfb0d6943925d0e` | REST schema and album/artist serialization changes; not an ActivityPub wire change. |
| Friendica | `ec809e9222fd0420b99a86e0f90a6285efa48de1` | Merge of 15 API integration-test additions/refactors plus PHPStan configuration; no runtime change. |
| Loops | `6e3657f2f3452e1d242b4ca9191d7ea225250f65` | `markdown-it` patch-version dependency update. |
| WriteFreely | `53419b5349da748069ac906cdeec4c52746110cd` | Merge covering admin/user-management workflows, export rendering, update indicators, SQLite NodeInfo stats, and release metadata; no direct AP behavior to port. |
| Pixelfed | `9cd849592c585b4e174e2acb2ad53c0731edef15` | Hungarian translations and Composer lockfile patch updates. |
| Discourse ActivityPub | `d89d1b0131bbce4dc4102b1409f797be39b41961` | French client/server translations only. |
| Friendica Addons | `ca420749a8df9cb47182476bc3d71578886886b6` | Restores a complete OpenID Connect login/account-linking addon; distinct from federation transport and not portable as a whole. |
| Mbin | `9597a5d3685e0e79e538a61fb0b69816da9c852a` | Reusable CSS layout utilities and notification DOM attributes; no federation semantics and no direct fit for our React FE. |

## Security comparison and source change

Hollo's documented cross-origin Delete/Update/Announce risks were compared with
the BE receiver. Known-object Deletes require author identity, remote group
moderation is separately constrained, remote Updates validate actor/object
identity, and an unknown Announce object is rejected rather than materialized
from embedded attacker-controlled content.

Added regression coverage in
`test/pleroma/web/activity_pub/object_validators/announce_validation_test.exs`
to assert that an unknown embedded object is rejected and remains absent from
the object cache. This is test-only; no federation behavior changed. The test
has not run because the current Windows Mix build stops in the native `majic`
dependency before project compilation. The separate dependency-free websocket
queue-limit unit check remains 3/3 passed; that does not qualify the handler
integration.

## Remaining latest-commit patches

- Castling.club
- dokieli
- Flohmarkt
- Hubzilla
- Hubzilla addons
- Ibis
- Iceshrimp JS
- Mitra
- PieFed
- Postmarks
- Sharkey
- snac2
- WAFRN
- XWiki ActivityPub
- ZenPub
- Streams
- Takahē
- Hollo
- Vervis
- Pleroma
- Iceshrimp.NET

## Remaining comparisons and qualification

- Fedify: finish comparing queued authentication/context handling with our verified direct-signer and same-origin request restrictions.
- Ghost ActivityPub: compare generic delete-cleanup error responses with our incoming Delete error handling and decide whether behavior should change.
- NeoDB: decide whether recommendation-source filtering and dismissed-item behavior maps to a concrete local discovery workflow.
- Websocket mailbox byte budget: qualify handler integration on a Linux build environment; local Windows Mix compilation is blocked by `majic` requiring POSIX `arpa/inet.h`.

## Surfaces

- Backend regression test changed in the canonical `unfathomably-be` tree.
- No frontend files changed in this batch.
- No server deployment was performed.

## Reconciled continuation - 2026-10-21

This continuation supersedes the `29/50` count and the 21-name pending list
above. Those entries had become stale relative to exact-SHA review receipts.

### Current latest-head status

- Matrix inventory: 53 entries, including one duplicate/settled entry.
- Behavior lanes: 52 total; 51 have source code and FediGroups is behavior-only.
- Current source heads fetched: 50 of the 51 source-backed lanes. The
  microblog.pub SourceHut identity is resolved, but its available mirror was
  synchronized on 2026-10-09; direct SourceHut reads return HTTP 418, so
  freshness after that sync is unverified.
- Exact latest-head patches reviewed: 48/50.
- Exact latest-head patches still open: 2.
- The two open heads are Iceshrimp JS
  (`1aac2e5b620e188ee86ed1d090a390f55b06c82c`) and Iceshrimp.NET
  (`6ec06d40161368f358826e81621e5398a87aa09f`). Both official patch URLs
  returned the host's Forgejo sign-in page, so neither subject line is treated
  as a patch review.

The count reconciles 19 additional distinct head dispositions after the
29/50 checkpoint: Hollo and Mitra; nine named patches in the 21-name list;
seven exact-head receipts already recorded in the head crosswalk; and the
patch-level Dokieli review. The seven crosswalk receipts are Castling.club,
Hubzilla core, Ibis, PieFed, snac2, Vervis, and Pleroma. The nine current
patches are Flohmarkt, Hubzilla addons, Postmarks, Sharkey, WAFRN, XWiki
ActivityPub, ZenPub, Streams, and Takahē.

### Remaining actions for the latest-head audit

1. Refresh microblog.pub from SourceHut or a mirror synchronized after
   2026-10-09. Its latest available `v2` tip is
   `9c8693ea555d6363c8e56798df640489fa6b4f44`; its retry patch changes both
   delivery workers from equality to `>=`. Existing local receiver, janitor,
   remote-fetch, and Nostr-backfill guards already handle counters at or beyond
   the limit. A regression test now covers Nostr counters both at and above it.
2. Obtain and review the current Iceshrimp JS patch through an accessible
   official or mirrored source.
3. Obtain and review the current Iceshrimp.NET patch through an accessible
   official or mirrored source.
4. Qualify the WebSocket mailbox byte-budget handler on Linux; Windows Mix
   compilation is blocked by `majic` requiring `arpa/inet.h`.

Fedify's actorless `FeatureRequest` behavior is already safely implemented by
`InboxGuardPlug`: only a verified active signer can supply an omitted actor,
the request ID must share that signer's web origin, and unsigned/relayed
requests do not receive the fallback. NeoDB's personal recommendation ranking
does not map to the generic federated-target search API. BookWyrm's status
delete navigation is already implemented in the FE, including native book
resolution and route restoration after a failed delete. Ghost's commit only
changes an admin REST endpoint's 500 response body; the local admin status
delete action does not serialize a caught exception, so no matching leak was
found. No production behavior change or deployment was selected. One focused
BE regression test now covers retry counters above the configured maximum.

The wider historical commit corpus is a separate workstream and is not folded
into the 50-head count: it contains 1,412 repository/SHA identities across 33
projects, with 806 explicit closed, 96 open, 271 pending, and 239 other
dispositions. Only 8 identities join through the partial SHA reference index;
the other 1,404 are receipt-unmatched, not proven unreviewed.
## 2026-10-21 follow-up disposition

- Latest-head progress remains **21/50 reviewed, 29 untouched**; this follow-up
  resolves an open comparison within the reviewed set and does not count as a
  new repository-head review.
- Focused open comparisons: **3 remaining** (Ghost failure responses, NeoDB
  discovery fit, Misskey mailbox-budget qualification). Fedify is closed as
  already implemented safely; its queue does not refetch JSON-LD contexts, its
  request signer is bound to the declared actor before acceptance, and signature
  retries revalidate the preserved request.
- Reconciled the Lemmy group-vote lane against current code rather than the
  stale gap note: moderator-gated updates, ActivityPub Group fields, remote
  policy parsing, local API Like/Dislike enforcement, and the FE editor already
  exist. Added focused CommonAPI regression coverage for restricted votes and
  vote Undo after a policy change.

### Follow-up update - 2026-10-21

- Repository-head review count remains 21/50 (29 untouched); follow-up comparisons do not increment the repository count.
- Closed Ghost delete-error privacy comparison by applying sanitized internal failure responses to account-migration restart handling in BE, with a focused regression case for the remote-account rejection.
- Closed NeoDB recommendations comparison as no-port: these are authenticated server-local product APIs, not a federation primitive. One focused follow-up remains: Misskey mailbox-budget qualification.
- The targeted Mix test was not rerun because the prior Windows invocation failed before executing tests due the space-containing workspace path and missing Unix tools; avoid another resource-expensive attempt until using a Linux build workspace.

### Current-head continuation - 2026-10-21

- Added Castling.club and Discourse ActivityPub exact-head reviews; no new code required. Castling's seven-day npm package age gate is already enabled by FE Yarn `npmMinimalAgeGate: "1w"`; its Node 26 line matches the FE toolchain. Discourse's current commit is French locale catalog work only.
- Reconciled the audit inventory to 23/50 reviewed current heads and 27 untouched diffs. Two implementation qualifications remain (Misskey mailbox byte budget and account-migration error sanitization), for 29 total actions.
- Qualification is still pending; do not deploy the new BE error handling until tests run in a Linux-capable workspace. The prior Windows attempt did not reach the test cases.

### dokieli and build-path update - 2026-10-21

- Reviewed dokieli head `c7d44232164bbd1b9ffde58028473de04f69c404`; the only runtime change is copy-dialog localization key selection, with no analogous workflow to port.
- Current review state: 24/50 refreshed heads reviewed; 26 diffs untouched. Focused qualifications: two (Misskey mailbox budget; account-migration error sanitization). Total remaining actions: 28.
- Pinned Midcom SSH preflight passed, but its connection timed out. No remote mutation occurred. Do not run another Windows compilation in the space-containing workspace; qualifications still need a Linux-capable workspace.

### Matrix continuation - 2026-10-21

- Reviewed current heads for Flohmarkt, Forgejo, Friendica, Friendica addons, Funkwhale, Hubzilla core, and Hubzilla addons. All are no-port for product-specific/template/translation/version/credential UI changes, except Friendica's canonical add-ons host discovery; the Hubzilla addon recipient guard's malformed array is already handled by BE recipient normalization.
- Updated the authoritative audit count to 31/50 reviewed, 19 untouched current diffs. The two unqualified BE changes remain the Misskey mailbox byte budget and Ghost-inspired account-migration error sanitization (21 total remaining actions).
- Friendica moved its add-ons CI source to `git.friendi.ca`; matrix current-head retrieval was redirected to the official host and resolved.

## 2026-10-21 resumed checkpoint (supersedes earlier tally)

Current status: 42 of 50 repository heads reviewed. Eight head reviews remain. Three code qualifications remain, for 11 total actions. Owncast remains closed and is not part of this queue. The Iceshrimp.JS head `1aac2e5b620e188ee86ed1d090a390f55b06c82c` remains unreviewed at patch level because the official Forgejo commit/API endpoints returned sign-in HTML from this environment.

### Heads reviewed in this continuation

- Ibis `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5`: documentation relocation and help-link updates; no runtime change to port.
- Mbin `9597a5d3685e0e79e538a61fb0b69816da9c852a`: shared Twig layout helpers and notification tests; no matching component model for a safe direct port.
- Mobilizon `f2590486f6ee056f01fa05412a16f9a08c65357e`: release-candidate version metadata only.
- NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b`: recommendation source/dismissal APIs plus dynamic pagination-size math; our discovery endpoints do not share that recommendation model or overrideable page-size defect.
- PeerTube `1e499b13d1ef16d1be2b2707b3e09f750764c43f`: translation updates only.
- Pixelfed `9cd849592c585b4e174e2acb2ad53c0731edef15`: translation updates and a dependency patch only.
- WordPress ActivityPub `64be4face5610b4535f4eb38fe0536779af85182`: excludes replies to remote posts from WordPress comment feeds/widgets; no equivalent local comments-feed behavior.
- Bonfire app `cafbb23cffbe4dcbf40a391afff658e312c536a1`: release version and localization metadata only.
- Bonfire ActivityPub adapter `48c9460c33b39ecd12016ba4fff281517e85b115`: checks runtime module enablement before dispatch; our active MRF policy list has no equivalent stale extension registry.
- snac2 `0c4f33b24c41fe38a5fb8ace5f72faac36577590`: release notes only.
- Streams `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`: preserves ActivityStreams values during signature preparation. The audit found a related local issue: native-object `name` values were HTML-escaped before federation. The BE now preserves the plain-text title and has a regression input containing an ampersand; this change is unqualified and not deployed.

### Remaining qualifications

- Misskey mailbox byte-budget change: needs focused qualification.
- Ghost-inspired account-migration error sanitization: needs focused qualification.
- Native ActivityStreams plain-text `name` preservation: source, regression input, and BE changelog are updated; needs focused qualification.

No test or deployment was performed in this continuation. WSL has no installed distro, Docker is unavailable, the workspace drive has about 11.6 GiB free, and the previously attempted Midcom SSH path timed out. Do not retry a Windows Mix test in the space-containing source path or deploy the unqualified changes.
## Matrix continuation 2026-10-21 (current checkpoint)

- Current-head review pass: 46/50 reviewed (42 at the previous checkpoint plus four distinct heads in this pass); four head reviews remain. The four reviewed heads are BookWyrm `158bfdb9cc7222475631ca25c72616fbde3f6961` (existing FE behavior already covers the delete redirect), Manyfold `7a5411e5aa209aa5af19017f48a43edc7bfd5d8c` (CI/fixture-only), Takahē `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` (packaging/ignore-only; 2024 head), and Wanderer `298d3369354862d96bd1f769880a047ca90e2b2e` (notification date filter absent from local FE).
- Concrete work queue: four current-head reviews remain and four code qualifications remain (Misskey mailbox byte budget, Ghost migration error sanitization, ActivityPub plain-text `name` preservation, and the new native-world delete return path). Eight scoped actions total in this pass; do not add these to the separate historical/API candidate counts.
- Added the FE native activity return-path helper and regression cases. It routes by validated explicit family/platform/object type and canonical ActivityPub ID, preserves the book-specific linked-item path, rejects credential-bearing/non-HTTP IDs, and never infers family from hostname. FE tests were not run; this change remains unqualified.
- Attempted the focused BE native-object test. It stopped before test execution because the Windows dependency Makefile requires `uname`; no assertion ran. Do not repeat this Windows Mix invocation. Find a supported Linux runner before qualifying BE changes.
- The Iceshrimp.JS endpoint review remains open: upstream web retrieval was unavailable, so it is not counted as a completed head review.
- Broader backlog remains separately tracked from the current 50-head pass: prior snapshot has 52 behavior lanes, 50 concrete source results against 51 source-backed records, 1,412 historical rows without a complete SHA-to-patch receipt join, an unresolved Mastodon 2026 receipt discrepancy (7/103 vs 14/103 plus six newer SHAs), 113/119 Mastodon 2025 candidates open, and 206 Native API/UI candidates open. These scopes overlap and are not additive; refresh/reconcile them after the current bounded pass.

## Matrix continuation 2026-10-21 (qualification and source-resolution update)

- The FE native-world return-path helper's focused Vitest suite passed: 1 file, 4 tests. This proves helper classification/URL behavior; the status-action-bar deletion wiring has no focused component test, so retain the feature as partially qualified rather than closing its qualification item.
- The first FE test invocation used missing `pnpm`; invoking the repository-installed Vitest binary directly succeeded. This is an execution-path note, not a source defect.
- The canonical source catalog has 53 rows and includes microblog.pub as `~tsileo/microblog.pub`, branch `v2`, provenance verified. Direct access to SourceHut's log endpoint returned HTTP 418; the accessible mirror reported a last sync of 2026-10-09 and is too stale to prove the Oct-21 head. Thus the identity is known, but exact current-head acquisition is still unverified. Do not claim the head is reviewed from the mirror alone.
- Current scoped patch-review progress remains 46/50 (four reviews open) and is not the same measure as the older catalog's 50 concrete source-head results against 51 source-backed lanes. The source-to-lane/current-head join remains unreconciled.
- Three backend qualifications remain: Misskey mailbox byte-budget, Ghost-inspired migration error sanitization, and ActivityPub plain-text `name` preservation. The focused BE test attempt failed during dependency build before assertions because the Windows toolchain lacks `uname`; no BE test result is claimed. Use a supported Linux runner rather than repeating that invocation.
- Total current scoped work remains four head reviews plus four code qualification items, with the FE item now partially unit-tested. No BE or production deployment occurred in this update.

## Matrix continuation 2026-10-21 (FE qualification evidence)

- Targeted ESLint completed with exit code 0 for `native-activity-resolution-path.ts`, `native-activity-resolution-path.test.ts`, and `status-action-bar.tsx`.
- Focused Vitest remains 1 file / 4 passing tests. Together these qualify the helper's validation/classification logic and the edited source's lint. No mounted status-action-bar or browser interaction test was run, so the delete-navigation wiring remains an integration check.
- Matrix head review counts did not change in this verification batch. Do not subtract an upstream review or claim broad matrix completion from FE qualification evidence.
## 2026-10-21 current-head delta reconciliation

- Owncast remains closed at v0.3.0. It was not queried or reopened.
- The latest refresh covered 51 source refs after excluding Owncast and behavior-only FediGroups. The active source-lane denominator remains 50; multiple refs can belong to one platform lane.
- Fifteen recorded heads differed from the prior receipt. Fourteen exact diffs were reviewed; the old XWiki receipt SHA is no longer advertised by the remote, so the live default-branch head was reviewed instead.
- Iceshrimp-JS is no longer access-blocked. A depth-limited, blob-filtered fetch inspected the current v2026.5.5 release metadata, the six-line SDK tsup stub, and the immediately preceding preload-path repair without cloning history or unrelated blobs.
- No production patch was selected from this head set. The dispositions are: Bonfire and Discourse localization only; dokieli document-questionnaire answer-copy workflow; Gancio ORM association correction; Ghost nginx image digest; Iceshrimp release/init-path correction; Lemmy PostgreSQL TLS trust change; Manyfold CA/ImageMagick image packages; Mastodon composer CSS selector with no matching FE component; PieFed passkey/cryptography package update with no corresponding local passkey implementation; Postmarks formatting-only lint change; snac2 removal of an MP4 attachment fallback that our PeerTube handling intentionally retains and tests; WordPress ActivityPub markdown-it bump absent from our FE dependency set; and WriteFreely's IPv4-transition-address SSRF guard already covered by Pleroma.HTTP.PublicAddress and redirect wire tests.
- The Postgrex lock is 0.22.4. Its current official options document says SSL uses peer and hostname verification by default when enabled. The Lemmy finding is therefore covered at our current dependency layer; do not copy its Rustls-specific implementation.
- The live XWiki default head 11c4871c5fbadc70ff9ea82d9aabc3434cf46f81 migrates a Flamingo heading stylesheet and adds visual integration coverage. This is a useful future FE visual-regression-testing lead, not a direct code port.
- Remaining immediate reconciliation: three configured/default branch mismatches (Friendica core, Friendica addons, Wanderer), plus the stale XWiki receipt mapping. The Iceshrimp login blocker is cleared.
- Historical ledger state remains 1,412 commit identities: 806 closed, 96 open, 271 pending, 239 other. The 367 open/pending dispositions are not a count of proven unique unreviewed patches; 1,404 SHA joins remain unmatched and must be reconciled before claiming a historical completion percentage.
- Separate stale Mastodon inventories still disagree: 2026 snapshots report 110 versus 122 queried commits and 38 exact/72 unmatched versus 103 ledger rows; 2025 has 113/119 marked open, and 206 Native API/UI candidates are not confirmed defects. These counts overlap and must not be added.

## 2026-10-21 branch reconciliation follow-up

This section supersedes the earlier provisional statement that three configured/default branch mismatches remain.

- Friendica core now follows the active default `2026.08-rc` head `c0333d2a8776dd3287a0487723e15f0c9a12b687`; `develop` is stale at `ec809e9222fd0420b99a86e0f90a6285efa48de1`.
- Friendica addons now use the canonical `git.friendi.ca` repository on `2026.08-rc` at `ce153ff6fe43bd21f08972acdd25e504bb6e2959`. The GitHub mirror's `develop` branch is not the current release-branch receipt.
- Wanderer now follows default branch `dev` at `298d3369354862d96bd1f769880a047ca90e2b2e`; `main` remains at the v0.21.0 release head.
- The old XWiki SHA `808ff9c...` is no longer advertised. Its current `master` head `11c4871c5fbadc70ff9ea82d9aabc3434cf46f81` was reviewed and replaces it as the effective source head.

The branch mismatches are resolved as audit decisions; the stale XWiki receipt remains to be reconciled in the current-head crosswalk. The effective refs and review rationale are recorded in `UPSTREAM_MATRIX_REF_RECONCILIATION_2026-10-21.md`.

## 2026-10-21 current-head count correction

- The earlier count of 15 is the changed-ref delta against the saved configured-branch snapshot.
- Resolving the branch/source mismatches exposed three additional current upstream heads: Friendica core `c0333d2a`, canonical Friendica addons `ce153ff6`, and Wanderer `298d3369`. Their diffs are now reviewed. Friendica core changes ten workflow/documentation files and no application files; the addon fix prevents WebDAV password readback; Wanderer removes a month cutoff from its notification query and adds focused tests.
- Iceshrimp's login-gated source diff was recovered with a blob-filtered shallow fetch. Its current release commit and adjacent initialization-path repair are reviewed.
- XWiki's old receipt SHA is not live; the current default head is reviewed as a replacement, not counted as the old commit's exact patch.
- Thus the active current-head comparison has 18 changed/current-head items reviewed from the original 15 plus the three branch-corrected heads, with the XWiki receipt replacement called out separately. No direct application patch is selected from these upstream changes.
- Open local follow-up from the WebDAV lesson: inspect whether nested sensitive ConfigDB values are redacted by `ConfigDB.to_json_types` before AdminConfigView returns them, and verify the update round-trip contract before considering a behavior change. This is a security review lead, not yet a confirmed defect.
- Remaining quantified audit work is the historical ledger reconciliation: 96 open plus 271 pending dispositions, and 1,404 unmatched SHA joins. The numbers are ledger state, not a verified unique count of unreviewed commits.



### 2026-10-21 Mastodon patch review: status idempotency and cleanup

Reviewed exact upstream patches: status double-submit fix e7cf257228b103229e012014b2284950f8e35b02; notification-request bulk cleanup 2a923aded81588387a7155966505be64bf2a65aa; generated annual-report deletion 82edaee8fcfe35684c7f7e210b0b5ea6d59488d5; reported-status retention cd4e10bb1d844a9bf78307201a8b24bd6e938745; preview-card status cleanup 3e5c4f1640b5e0c1d9b882f26bd92bfec189fb75; profile-description cleanup b6b52b92c74664074d94fd8b429f36141e335edb; and malformed WebFinger handling caf0908077b1ba07e6ec3416d8c9ecdd33af234a.

- The status idempotency patch addresses mutable service-instance state. Unfathomably instead serializes keyed requests in the HTTP plug and replays the recorded response, so no service-level port was justified by this diff.
- Notification requests, generated annual reports, and PreviewCardsStatus are Mastodon-specific records; the local notification destroy-multiple endpoint is not the same operation.
- Account-deletion retention for report-linked statuses and removal of profile/media-related records remain local-equivalence follow-ups; they are not closed by this review.
- The WebFinger patch adds explicit empty-username and empty-domain rejection. Existing local coverage exercised the empty username; a matching empty-domain regression case was added to the focused test file. Qualification is pending.


### 2026-10-21 current-head follow-up: Friendica, BookWyrm, PeerTube, and notification requests

Correction to the previous Mastodon entry: the exact diff for notification-request bulk dismissal (baab7b8768d4e88037b3875672f416fe5c0897bc) has now been retrieved and reviewed. It enqueues FilteredNotificationCleanupWorker with all sender account IDs before destroying the request rows, then deletes matching filtered notifications in batches. Unfathomably does not have Mastodon''s NotificationRequest model/API, so this behavior is not directly portable. Upstream: https://github.com/mastodon/mastodon/commit/baab7b8768d4e88037b3875672f416fe5c0897bc

Friendica exact behavior patches reviewed:
- 0c45e5018248aa613ad25b5a16bc951750dcf1a2 advances notification paging boundaries before attempting per-row conversion, and skips conversion exceptions.
- 239565c3e5cfe5e1b7500128f5860c2477e106de keeps a separate paging-id when a grouped reply contributes its parent thread item to the Friendica group timeline.
- 73d0bcbe0acc96c2c407ca450a80d46520da859c groups direct messages by parent URI, computes predecessor links for thread presentation, and scopes read/delete operations to the selected user''s thread.
Upstream commit links: https://github.com/friendica/friendica/commit/0c45e5018248aa613ad25b5a16bc951750dcf1a2 ; https://github.com/friendica/friendica/commit/239565c3e5cfe5e1b7500128f5860c2477e106de ; https://github.com/friendica/friendica/commit/73d0bcbe0acc96c2c407ca450a80d46520da859c

Local comparison: notification pagination operates on raw Notification rows and emits Link headers before NotificationView conversion, so the specific cursor-stall mechanism is already avoided. Rendering still bulk-prepares related actors/statuses; the inspected path does not isolate a single unrenderable row. This remains a log/test follow-up, not a confirmed defect or implemented change. Friendica''s group paging-id is tied to its UNION of root posts and parent-thread items, unlike the local root-only group-feed contract. Its legacy mail-conversation grouping/predecessor reconstruction also differs from the local one-to-one Chat model. No direct code port was justified from these three diffs.

Current-head spot checks: BookWyrm''s latest entries include the already-reviewed status-delete redirect and an aiohttp dependency bump; PeerTube''s latest ten entries are translation updates. Mobilizon remains at the already-reviewed Sep 30 release head. These checks do not constitute completion of the remaining project matrix.

Qualification note: the empty-WebFinger-domain test was added, but the Windows invocation failed while building :gun because its Makefile requires uname; the test itself has not run.


### 2026-10-21 current-head follow-up: WordPress ActivityPub and NeoDB

WordPress ActivityPub exact patches reviewed:
- 64be4face5610b4535f4eb38fe0536779af85182 excludes replies to remote ActivityPub posts from WordPress''s public comments feed and comment widgets.
- aa65a64a683a4b97899fdf110d9d92d7ab16f099 bounds remote attachment candidates, validates absolute HTTP(S) URLs, classifies media, and skips unusable entries.
- dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1 builds remote summaries from filtered content and honors the WordPress more tag on permalinks.
- 0804329b42674988af3ec0a924b452cc556b385a adds a reactions block display style.
Upstream links: https://github.com/Automattic/wordpress-activitypub/commit/64be4face5610b4535f4eb38fe0536779af85182 ; https://github.com/Automattic/wordpress-activitypub/commit/aa65a64a683a4b97899fdf110d9d92d7ab16f099 ; https://github.com/Automattic/wordpress-activitypub/commit/dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1 ; https://github.com/Automattic/wordpress-activitypub/commit/0804329b42674988af3ec0a924b452cc556b385a

Local dispositions: the media boundary is already stronger in BE: AttachmentValidator caps URL candidates at 32 and rejects unsafe schemes/hosts, while ArticleNotePageValidator caps remote media inspection and preserves overflow as links. The reader-comments feed and WordPress block editor changes have no direct equivalent in this client/server stack. No port justified.

NeoDB exact patches reviewed:
- 46d9c4251f98cd04ccf616518190903d54bcae9f parses podcast episode cursors and falls back to page one when malformed.
- a945c3fa09b6a69e20daceb345d2de36700987b0 uses signed GET for remote identity refresh during account migration.
- 7c834971285b2cd243ae68ef6ccda018e267289b adds recommendation source filtering and a dismissed-items list.
Upstream links: https://github.com/neodb-social/neodb/commit/46d9c4251f98cd04ccf616518190903d54bcae9f ; https://github.com/neodb-social/neodb/commit/a945c3fa09b6a69e20daceb345d2de36700987b0 ; https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b

The timestamp cursor is a Django HTML endpoint, not the Mastodon ID cursor contract we expose. Recommendations are catalogue product UX rather than federation semantics. The signed identity-refresh patch may apply: local Object.Fetcher has an InternalFetchActor signed retry, but this pass did not prove that the account-migration/user-refresh path uses it. Keep that path as an open audit item; do not mark signed refresh complete until traced.


### NeoDB signed actor refresh path follow-up

Traced the local route: UserRefreshWorker.refresh_actor/1 calls User.fetch_by_ap_id/1; the shared Object.Fetcher uses InternalFetchActor for signed fetch fallback, and the existing content-negotiation tests include 401/403 signed-fetch cases. This is consistent with the NeoDB lesson but keeps signing conditional instead of signing every actor refresh. No duplicate signer implementation added. The focused test coverage is at the shared fetcher layer; an explicit account-migration refresh integration test was not run or verified here, so do not claim that end-to-end lane qualified.

### 2026-10-21 current-head follow-up: WAFRN

The refreshed source snapshot contains 54 resolved refs (refs, not a one-to-one platform count). Reviewed WAFRN's current merge context and exact commits from PR #855: `8bf07e132d4d3ceaf0dea4d402f831dc739155cc` (Bluesky polls), `abc573676951b637f2956468a9aaa4f371539508` (mutes), and `ef55df833452fde324ad8e51fcfdba585afcfea1` (Bluesky account migration).

- WAFRN's mute patch adds independent notification and repost visibility flags. Local Mastodon relationship output already exposes notification-mute state, and local feed filtering already has a separate repost-mute relationship. No equivalent gap or schema migration was found, so no duplicate implementation was selected.
- WAFRN's identifier helper strips invisible Unicode and rewrites user input. Local ATProto validation uses an anchored ASCII handle grammar and rejects such input rather than silently mapping it to another identity. Preserve rejection semantics; do not copy lossy normalization.
- WAFRN poll support depends on its Assembly external poll service, adds a close-ended-poll migration/worker, and stores external poll references. AT Protocol has no native poll record in the reviewed implementation. This is a potentially valuable product-level integration, but it is not a portable commit-level fix; defer until the service, privacy, and data-ownership contract is deliberately selected.
- WAFRN's migration resolves PDS endpoints from DID documents. Local ATProto code already validates DID-document identity and uses bounded public-HTTPS HTTP paths; no PDS-origin gap was established by this patch review.

No backend/frontend source or production deployment changed in this review entry. The current-head denominator (54 resolved refs) is still distinct from the earlier 50-lane review counter and must be reconciled before reporting a completed percentage.

### 2026-10-21 current-head follow-up: Flohmarkt, Castling.club, and ForgeFed

Latest official refs queried directly on 2026-10-21:
- Flohmarkt `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`: keeps the tag-cloud DOM container present when an item has no tags, so client-side tag addition has a target.
- Castling.club `9425d14be5c78941fbb4d5efecda6ee4dff34eb9`: updates its JavaScript/Nix dependencies and adds npm's seven-day minimum-release-age gate.
- ForgeFed `1d78dce2b483ba292fe7ee1de6732c0105f95914`: corrects a typo in its actor-programming article.

No source port was selected from these patches. Flohmarkt's fix is tied to its own item-tag editor DOM and has no equivalent local mutation path. Castling's ecosystem-specific dependency bumps do not transfer to the Elixir backend; the useful package-age policy is already enabled in the FE's `.yarnrc.yml` as `npmMinimalAgeGate: "1w"` with Yarn 4.18.1. ForgeFed's change is documentation-only. The earlier WAFRN patch review likewise found no duplicate mute/handle-validation fix, while its Assembly-backed Bluesky poll bridge remains a larger external-service product decision.

Count correction from the current audit status: the API/UI view is now 1,207 dispositioned and 205 open/revalidation out of the same 1,412-row `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`; the older 206 figure is stale. The 54-ref current-head receipt is a separate, overlapping ref count, not a 54-platform completion claim. The full matrix objective remains open. No runtime source, build, tests, or deployment changed in this tranche.

### 2026-10-21 current-head follow-up: Mastodon and Pleroma

- Mastodon current head `9390d7d2f285926260c3c5c0b4fd06c726aebc70` fixes excess horizontal scrolling in the media modal and removes a nested scroll wrapper from the search-results page while keeping `data-nosnippet` on the actual scroll container. The local media modal already has `overflow-x-hidden`; the inspected local composer search-results component renders one `ScrollableList`, not Mastodon's nested `Scrollable` + `ScrollableList` structure. No CSS or component port selected. Route-level composition of every search view remains unverified, so this does not close the broader FE page audit.
- Pleroma current head `687fa6e1b222ec3ebd1d7eb400b579ea86333312` is a merge of two Debian/mise installation-documentation clarifications (Erlang source-build behavior and curl/build prerequisites); its patch contains no runtime code change. It is not a current federation behavior fix.
- GitHub REST requests hit the unauthenticated rate limit; Mastodon was resolved via its public Atom commit feed. Pleroma was resolved from its canonical Forgejo API after GitHub and a GitLab-style URL proved to be the wrong endpoints. No Git command was used in this continuation.

Current-head review is still not a proven 54/54 completion: the refreshed 54-ref receipt and the separate 50/51 source-to-lane join have not yet been reconciled by exact repository and SHA. Historical API/UI status remains 1,207/1,412 dispositioned with 205 open/revalidation; it is an overlapping view, not additive to the current-head work.


### 2026-10-21 continuation: current-head commit dispositions

- **Misskey** `27a426c02d8b43fd5deec9f4fd9b653869ef8b35`: actionable Node.js security baseline update. Raised the FE package engine floor, pinned development/build Docker images and `.tool-versions` to Node 26.12.1, and aligned setup documentation. This follows the official Node.js October 2026 security release; no test/build was run in this edit pass.
- **Ibis** `4cf6aba...`: repository documentation/link organization only; no runtime behavior to port.
- **Vervis** `08ce4d...`: mirror-link documentation/UI change only; no runtime behavior to port.
- **WAFRN** PR 855: no safe local port identified. Existing mute handling and notification controls cover the applicable local behavior; the Bluesky poll bridge depends on an external service and is a product/operations decision, while the migration is WAFRN-specific.
- **Flohmarkt** `87ac2c...`: empty tag-cloud container preserves client-side tag addition; no matching local mutation workflow to port.
- **Castling.club** `9425d14...`: Yarn package-age gate is already enabled locally; remaining changes are dependency/Nix maintenance.
- **ForgeFed** `1d78dce...`: documentation typo only.
- **Mastodon** `9390d7...`: modal horizontal overflow behavior is already covered locally; inspected search results use a single scrolling list, so no matching defect found in that component.
- **Pleroma** `687fa6...`: Debian/mise installation documentation only.
- **snac2** `b987757...`: reverts a PeerTube adjustment already assessed; no new port.
- Snapshot basis remains `docs/UPSTREAM_MATRIX_HEADS_2026-10-21T2151Z_HTTP.csv`: 53 resolved refs and FediGroups blocked by antibot. No refreshed snapshot was generated because the available refresher is Git-based and this task's constraints prohibit Git commands.



### 2026-10-21 continuation: Streams current-head patches

- Reviewed release SHA `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e` and development SHA `d7cf0472b7fef9052600d6f20ed8822c2dc51735` from the 21:58Z head snapshot.
- The release sanitizer/storage rewrite is specific to Streams' `ASObjectStorage`; no broad escaping rewrite was copied without a separate storage/rendering review.
- The development array-valued verb behavior is already covered by `Type.first_known/2` and inbound normalization. Added scalar-equivalent singleton `object` array normalization before validation, preserving multi-object arrays, with an Announce regression case.
- Receipt: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_STREAMS_ARRAY_VALUES.md`. Test/build/lint and synchronization remain pending; no deployment.
- Matrix SHA and lane counts are unchanged; the last snapshot has 53 refs across 52 unique projects, including separate Streams release/dev refs.
- Correction to the earlier answer: there is no separate 206-row Native API/UI candidate file. The 206 is the open/revalidation count over `docs/UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`. `authoritativeledger-native-api-ui-3388.csv` is a historical owner snapshot, not the current candidate selector. Revalidate each repository, full SHA, disposition and accumulated evidence against the audit status before changing a row.



### 2026-10-21 continuation: WAFRN and Hollo current-head patches

- Re-fetched WAFRN main and Hollo main over their read-only HTTP APIs; both SHAs match the latest local matrix snapshot.
- Patch-reviewed WAFRN commits 8797c753a991241f4518560ed3a1c0e17aba711a (legacy HTTP-signature header), 835a6675f1d2c023c7591224b650370704a5ff9b (missing reply ancestry), 78873ce62931f935264b2d9b60fd950ebe01eeb9 (inaccessible reply placeholder), and 5fcfaf333f41ecafb84896f7651b623cb2668189 (poll query shape). Existing verifier/thread-repair behavior covers the compatible pieces; other ideas are unsafe or lack a matching local query/telemetry basis.
- Reviewed Hollo head e1523e6f9971b35dbff27017fb4d8a2bfc9b1081. Its srvx/Hono streaming, forwarded-host, disconnect-cancellation, and lifecycle changes are architecture-specific; the local BE uses Plug/Cowboy/Ecto, and no direct change was selected.
- Receipt: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_WAFRN_HOLLO.md`. No source/test/changelog edit or deployment in this comparison batch; prior Streams singleton-array source/test change remains unqualified.
- Only these two project refs were refreshed. Full 53-ref current-head inventory, broader source review, and exact receipt reconciliation remain open.


### Native API/UI candidate update - 2026-10-21

Closed the exact Pixelfed NodeInfo cooldown row `85076062473bbb127666f826330781ae14d41abd` after comparing the complete upstream patch, current `Pleroma.Instances.Instance` and `ReachabilityWorker` ownership, the 129/129 historical ExUnit receipt, and the deployed `native3385` source manifest. The detailed source hashes and scope are in `UPSTREAM_MATRIX_AUDIT_STATUS_2026-10-20.md`. Current API/UI view: 1,208 dispositioned, 204 open/revalidation, 1,412 total. No product source or runtime deployment changed in this review.

### Native API/UI candidate revalidation - Sharkey clock, input, and select

The exact Sharkey row remains open after checking the full diff, scoped receipts, canonical FE source maps, and public artifacts. Select and relative-timestamp source maps match current FE, but the current input bundle is absent from the live artifact and the saved qualification is globally unqualified. The clock widget timing changes have no direct local widget counterpart. The ledger and audit status now record the deployment gap; no code or deployment changed. Current API/UI view remains 1,208 dispositioned / 204 open-revalidation / 1,412 total.
### Native API/UI candidate close - Bonfire generated changelog pointer delta

Closed the exact Bonfire commit 5bd02b329e19bc59a4b3076f1b35b848fc64313e as generated changelog metadata only. Its diff changes one generated note file. It adds 223 component commit pointers; 12 exact refs already exist as separate ledger identities, and those rows retain their own dispositions. The remaining 211 are outside this window and were not added to the corpus. Current API/UI view is 1,209 dispositioned / 203 open-revalidation / 1,412 total. No product source, changelog, or deployment changed.
### Native API/UI candidate close - Bonfire dependency refresh

Closed the exact Bonfire dependency-refresh row after comparing the parent diff, all 18 revised component pins, and the changed packages against current FE/BE behavior and the local BE lock. Shared packages already match or exceed the candidate versions. Bonfire-specific ACL, category-boost, label, and ValueFlows semantics do not establish a new local gap; the clone helper also hides failed pulls. No local source or deployment changed. Current API/UI view is 1,210 dispositioned / 202 open-revalidation / 1,412 total.
### 2026-10-22 Native API/UI Discourse anonymous site-payload comparison

- Reviewed exact Discourse `67c4c3c5315ae520157517e105459b0e191b0954`. Native BE has no `/site.json` or sidebar-section route. The adjacent native verified URL alias lookup used a node-local cached object despite best-effort peer eviction; it now reads the canonical object row directly from Repo before current visibility checks.
- Updated BE `changelog.txt` and kept the exact ledger row open as `native_site_json_route_absent_alias_audience_read_implemented_qualification_pending`. API/UI count remains 1,293/119/1,412. No test/build/deployment ran and no live node changed; shared Node jobs remain active.
### Correction: Discourse anonymous site-payload candidate status - 2026-10-22

- Exact row `67c4c3c5315ae520157517e105459b0e191b0954` was already closed in the retained 1,412-row owner snapshot `ledger-native-api-ui-3727.csv` as `native_public_payload_privacy_durable_repair_qualified_deployed_closed`. The raw underlying CSV had a stale pending string; it now matches the existing qualified/deployed evidence. The 1,293/119 count is unchanged.
- The current-row read in `ObjectUrlAlias` is a separate follow-up hardening discovered during source inspection. It remains untested and undeployed; it is not counted as a new matrix closure.
### Final correction: site-payload row remains open - 2026-10-22

- Do not use the historical 3,727 owner snapshot to close the exact row. The audit status says it is not a current mirror and the associated progress hash mismatches; the native3158 note says the primary owner markers were not rereviewed. The current ledger remains qualification-pending after the alias read-path fix. Count remains 1,293/119/1,412.

### 2026-10-22 Native API/UI Forgejo icon semantics revalidation

- Closed exact Forgejo `8d4835bb8f54f837e9879fb270bc32e82cc3825c` as `native_forgefed_issue_lifecycle_text_labels_no_icon_port_closed`. The peer patch only changes issue/milestone glyph names and sizes. Native ForgeFed presents ticket state with visible text lanes and Archived/Work in progress labels, backed by focused assertions; it has no equivalent milestone metadata card.
- Canonical window ledger and audit move from 1,293/119 to 1,294 dispositioned / 118 open-revalidation / 1,412. No source, tests, changelog, build, deployment or live node changed. Receipt: `E:\codex-state\native-api-ui-forgejo-milestone-icon-semantics-20261022T072833Z\review-receipt.json`.
### Native API/UI exact no-port closure: Forgejo package Content-Length (2026-10-22)

Closed forgejo/forgejo@5175a75f49bf83790981bf20d4da391f1e7bbe74 after comparing the complete five-path patch with native routes and stream ownership. The peer patch adds stored package-blob size to Forgejo's package-serving helper; native Pleroma has no package or registry endpoint. Native remote media proxying follows a separate content-length validation, HEAD and Range contract. This closes only the exact package-serving comparison and makes no media-proxy parity claim. Relevant source and range-test text were inspected, not run. No product source, test, changelog, build or live node changed. Native API/UI tally moves from 1,294/118 to 1,295/117 out of 1,412. Receipt: E:\codex-state\native-api-ui-forgejo-package-content-length-no-port-20261022T074736Z\review-receipt.json.

### 2026-10-22 continuation: Friendica and ActivityPods image-path commits

- Refreshed official Friendica `2026.08-rc`: head remains `faf0ce587f0d8a289efd84b6ab997d956ccd0ea9`. Reviewed `c4ba51954cc57c3c8f0b38f037f5ffb0d7e27912` and `5e29937cab608b56771d5950094caa746b46062c`: GD decode admission now budgets for a second full bitmap during rotation/scaling. Native media helpers instead run ImageMagick as bounded external processes with memory/map/disk/thread caps, private scratch limits and operation timeouts. No matching in-process GD decode path was identified; no duplicate pixel-budget port selected.
- Refreshed official ActivityPods `master`: head remains `447325b127c7325b0be1d0a9dbc2783ca0c436e9`. Reviewed `1ddefe9fe00754aa1adf4bcd1d0e2eb35b7188e7`: browser profile-picture compression targets 200 KiB by downscaling and forcing JPEG over white. Not ported: it discards avatar transparency and would decode before proving image dimensions are safe; this is not a safe generic FE upload policy.
- These are reviewed/no-port dispositions for these exact image changes, not claims that all image-processing risks are closed. No product source/test changed and no test, build or deployment ran in this comparison slice.

### 2026-10-22 continuation: GoToSocial URI consistency and Lemmy security heads

- Refreshed GoToSocial `main`; head remains `311cecaeb6e302509c847d20e21185a7ec41d28d`. Its `SameHost` checks bind dereferenced account/status IDs, URLs, attribution, final URI and initial request URI to one punycode-normalized host. Local activity validators already enforce complete IDNA-aware HTTP-origin containment for core actor/object IDs, which also includes scheme and port. A blanket initial/final host rule could reject intentional cross-host redirects and migrated actors, while object and attachment URLs have separate semantics. No global port selected; account dereference and canonical URL parity remain a scoped follow-up, not claimed closed by the core object-origin checks.
- Refreshed Lemmy main; current head advanced to `f462da567f1555d76ef0055617f96b5d061a6b3e`. Reviewed that commit allowing users to block local admins; the local code search found no dedicated `CantBlockAdmin`-style refusal to remove, so no direct behavior change selected.
- Reviewed Lemmy `c863b1605468662a3aaeae966e57447f9c90c35a`, replacing an accept-any-certificate PostgreSQL TLS connector with public-root verification. Canonical BE locks Postgrex 0.22.4; its official documentation specifies certificate and hostname verification for `ssl: true`. No adapter patch is justified. Keep non-TLS as the existing default for local/container databases; do not force TLS globally.
- No tests/build/deployment ran in this comparison slice. No additional matrix tally changed.

### 2026-10-22 continuation: Mastodon current-head UI patches

- Refreshed Mastodon `main`; head advanced beyond the saved snapshot to `a8b8d3780e8df3861cb57abad9c1ac2b12a81834` (remove obsolete appearance-trends preference). The setting has no matching local user preference, so no port.
- Reviewed `c4ca1bbbc5505372f22e69d6f97855b48f2a84ab` (category-filtered moderation response presets). Current FE/BE have no matching warning-preset entity, route, or UI workflow in the inspected source search; do not turn a refinement into a new moderation subsystem in this matrix pass.
- Reviewed `baa738bf8a46fea5fcee39cf082dfda8646c32b5` (render pinned badge in status header). Local legacy and pure status renderers already display a pinned `StatusInfo` when the list supplies the `featured` flag; account timelines also load the pinned collection and pass those statuses as featured. No FE change.
- Exact no-port/already-present dispositions only; no source/test/build/deployment change and no matrix-row count adjustment.

### 2026-10-22 continuation: BookWyrm list-search and rating aggregation

- Refreshed BookWyrm `main`; head remains `45c86b12d3475e1a0a52ccd25d40b1973a41f367`. Reviewed `e87e1f45dc5d42f297019c9e4eddbdccdec84970` (search list authors), `51bb0dbdec259c2b8f3471f5beb6333f532b5c39` (include author in list-item search), and `3b740de3e99be466181cbb62a9bdfc789cd9f55a` (deduplicate rating aggregates by user and ignore unrated reviews).
- Local Books UX already provides public catalog discovery and a shelf search labeled for title, author, ISBN, format and identifier. The BookWyrm list filter is for curated book lists, while its superlative aggregates have no local UI/data owner; no direct source patch selected.
- The independent BookWyrm permissions concern and local reading-state ownership checks remain separately tracked; these list/search commits do not change that security assessment. No tests/build/deployment ran and no tally changed.

### 2026-10-22 current-head audit continuation (in progress)
- Discourse: reviewed mobile nested-thread layout commits `3a7581a94f76` and `ed3278ea76b6`. No port selected: Unfathomably's thread renderer uses a fixed avatar gutter and depth connector rails, not progressively indented reply cards.
- Pixelfed: reviewed current head `99462454d0cc`, including media-ready retry backoff `78e7dc0c92c1`, OptiPNG tuning `1298cd72018c`, and filesystem permission parsing `459794ad5e6f`. No port selected: local uploads are synchronous and use bounded ImageMagick/ffprobe paths; these PHP/Laravel mechanisms do not map directly.
- Manyfold: reviewed current head `f78be8b5a584`, including expanded F3D format discovery `119053e55f5e` and F3D 4/Draco runtime updates. Implemented bounded, explicit-action PLY mesh/point-cloud preview and same-origin Manyfold PLY file discovery; broader 3MF/Draco formats remain deferred pending decompression/runtime hardening. Source/tests/changelogs changed in canonical BE and FE; qualification is pending.
- NeoDB: reviewed `3cee2101a0cb`, `cb877ba099f6`, `7c834971285b`, and `46d9c4251f98`. EXIF thumbnail orientation/dimension rewrite is not our upload pipeline; recommendation-dismissal API has no direct local counterpart; malformed podcast cursor fix does not map to an equivalent unvalidated local endpoint. No port selected.
- Mobilizon: refreshed `kaihuri/mobilizon` main through `f2590486f6ee`; reviewed `1bf5107a0270`, `b00757c22341`, and `ff6cf4a0c0e3`. Local `ActorExtensions` already preserves bounded unknown actor properties, so added a regression test for `todos_url`; media retry policy is not copied without evidence that local media retries lack equivalent bounds.
- Funkwhale: the public GitLab API response was not parseable/useful; this lane remains pending and is not counted as reviewed.
- Proxmox outage: user reported a brief proxmox1/proxmox2 outage; no social logs were inspected in this commit-audit slice and no application incident is inferred from that notice.
- No tests, builds, deployments, or production changes were run for this slice. Next: continue refreshing and reviewing current matrix heads; run consolidated qualification after the review/implementation batch.

### 2026-10-24 current-head continuation: Funkwhale

- Refreshed the official Funkwhale `develop` head through GitLab's REST API. The current head remains `69b1926972a9719940a3523f44ad521bb2ff7911`; intervening commits are Weblate translations and release/changelog metadata.
- Reviewed `cf59a66aec5071d6fbc7a2fd379792f84e3b8b62`, which validates requested OAuth scopes against the caller's permissions and removes pre-existing apps with Funkwhale-specific instance/report scopes from non-superusers. The local Mastodon app controller already calls `Scopes.validate_user_scopes/2`; admin scopes are limited to active staff, and API routes enforce required scopes. Funkwhale's granular `instance` and `reports` permission model has no direct local equivalent, so its destructive data migration is not portable.
- Reviewed `767d145b8ce2e312facbd2e742e1f79b63ff411e`, which adds expiring/revocable share tokens for private hosted audio-library streams. Unfathomably's federated audio items are public ActivityPub objects and the BE has no private track-library stream API, so a share-token system would not address the same workflow.
- Reviewed `0de59641b38524e9ce95ba0a9f41297e990f620e` (Funkwhale Poetry lockfile only) and `1d1f73cbcafc40657b150f743c2fac8200d7a535` (release-announcement account link only). Neither yields a local runtime change.
- No source or product changelog change was selected. This closes the previously pending Funkwhale current-head comparison only; it does not change the separate 1,412-row historical ledger counts or the overall matrix objective. No tests, build, or deployment were run.

## Workstream checkpoint - 2026-10-24

### Legacy commit ledger
- The canonical BE source is `lib/pleroma/http/activitypub_document.ex`. The earlier `activity_pub_document.ex` reference inserted an erroneous underscore; it is not a missing source file.
- The 2026-10-23 `NEXT5` slice is historical, not the current row state. The canonical CSV now records row 489 as implemented/release-pending, row 555 as open, row 556 as open, row 557 as closed with its dependency-owner receipt, and row 632 as implementation-qualified/release-pending. Do not overwrite these dispositions from the older slice note.
- The path reconciliation does not close the remaining row-level evidence gates. The last recorded global count was 1,207 dispositioned and 205 open out of 1,412; this turn did not recompute that global count. Keep it separate from current-head matrix coverage.

### Current matrix heads
- The saved snapshot contains 53 refs across 52 projects. The latest refresh resolved 52 refs: 48 unchanged and four moved; the SourceHut `microblog.pub` ref remains unresolved and must not be treated as reviewed.
- Funkwhale: reviewed current source changes; no portable behavior gap was found in OAuth scope policy or private hosted-audio share tokens.
- Pleroma: legacy sequence deletion is already represented locally with rollback support; the captcha constraint and lock version already match the reviewed upstream fix.
- WordPress ActivityPub: underscore hashtag preservation is already present and covered by local tests.
- PeerTube: the scheduled-live inclusion change controls PeerTube's own REST browse query, not server-to-server ActivityPub delivery. Unfathomably already normalizes scheduled-live metadata; no equivalent REST option should be added to the federation path.
- SourceHut's canonical log could not be fetched through the available browser source, and its GitHub mirror is explicitly non-authoritative. Resolve against SourceHut or a verified synchronized mirror before reviewing that ref.

### 2026-10-24 historical ledger continuation: Gancio row 288

- Closed exact historical row 288, les/gancio@28181f0c8198848262158e405a87d9ff37de2fa7, as native_bounded_integrity_proof_safe_noport_closed. Gancio verifies an attached proof before it checks the HTTP-signature actor and logs proof/signature payload material; the inspected handler does not consume the extra proofActor argument. Unfathomably's bounded proof verifier remains limited to the existing forwarded-origin path, avoiding unauthenticated remote-key work and an interoperability-breaking generic rejection with no handler consumer.
- Updated UPSTREAM_MATRIX_WINDOW_2026-10-01.csv with the row disposition and evidence; created one pre-edit backup. Historical ledger tally advances from 1,408/4 to 1,409 dispositioned / 3 open / 1,412 total. The original 206-candidate cohort advances from 202/4 to 203/3.
- Remaining open cohort rows are Mobilizon 1bf5107a027066fddb4117c60fd5850c643ae2fb and b00757c22341e829270de39673cc4df52e7b1c20, and Pixelfed ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f. The 54-ref current-head review remains a separate count.
- No product source, changelog, test, build, or deployment changed.

The two streams remain independent: legacy row dispositions do not advance current-head coverage, and current-head reviews do not close historical rows.

### Iceshrimp.JS current-head security review, 2026-10-23

- Retrieved the official dev-branch head (`2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`) and screened the v2026.5.4 security batch plus v2026.5.5 release commits.
- Confirmed existing local counterparts for image pixel/axis rejection, scoped administrator access, generic login failures, bidirectional block-notification suppression, and anonymous static-page visibility checks.
- Added receipt `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_ICESHRIMP-JS-SECURITY.md`. This lane is explicitly partial: queue dashboard, CSP, XML escaping, admin nil guards, moderator password-reset boundaries, and exact MFA/rate-limit mapping remain open.
- No runtime changes or deployment resulted. Continue the current-head audit from this open Iceshrimp.JS window; do not treat this note as a closure or as a completed matrix.
### Discourse current-head review, 2026-10-24

- Screened the latest 15 upstream commits through `eafa0d1225af9f7a1f1d077a807d055c86ce8b9d`; examined the direct diffs for the public chat polymorphic-type filter, Post Voting edit authorization, chat video-title escaping, and staff-action-log HTML allowlisting.
- The class-name resolver and trusted-HTML issues have no corresponding local path in the inspected APIs/views. AI tooling and Post Voting UI are product-specific. Existing reply creation below locked objects is guarded; edit authorization for existing replies under a remote lock remains an open, narrow comparison.
- Receipt: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_DISCOURSE_CURRENT_HEAD.md`. No runtime change or deployment.
