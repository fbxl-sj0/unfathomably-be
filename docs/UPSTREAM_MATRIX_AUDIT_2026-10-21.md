# Application Matrix Latest-Commit Audit

Audit checkpoint: 2026-10-21

## Scope and counts

The existing coverage inventory has 53 repository or behavior rows. Current
default-branch heads were refreshed for 50 source repositories (94.3%). Three
rows were not part of that fetch: one previously settled row intentionally was
not reopened, FediGroups is a behavior-only target, and the microblog.pub
SourceHut repository identity remains unresolved.

Head discovery is not patch review. Thirty-one latest-commit diffs have
received focused review; 19 of the 50 refreshed diffs remain untouched. The
Fedify, Ghost, and NeoDB follow-up decisions are closed. The Misskey-inspired
mailbox budget and Ghost-inspired error sanitization each need focused
qualification, leaving 21 discrete actions: 19 untouched diffs and 2
qualifications. The Misskey streaming commit yielded a BE mailbox-byte budget,
adapted to our Phoenix transport rather than copied as a socket-buffer API.

The old GitHub locations for 18 repositories returned 404. Their canonical
project hosts were resolved before fetching heads:

- Flohmarkt and Forgejo: Codeberg
- Funkwhale: `dev.funkwhale.audio`
- Gancio and Hubzilla core/addons: Framagit
- GoToSocial, Mitra, PieFed, snac2, Streams, Vervis, and WAFRN: Codeberg
- Iceshrimp JS and Iceshrimp.NET: `iceshrimp.dev`
- Mobilizon: Framagit
- Pleroma: `git.pleroma.social`
- Sharkey: `activitypub.software`

The dated coverage CSV remains an immutable earlier snapshot; these resolved
hosts are recorded here rather than rewriting its historical rows.

## Latest commits reviewed

| Project | Commit | Disposition |
| --- | --- | --- |
| ActivityPods | [`447325b`](https://github.com/assemblee-virtuelle/activitypods/commit/447325b127c7325b0be1d0a9dbc2783ca0c436e9) | Do not port the canvas-to-JPEG path as written: it rasterizes non-SVG formats and can lose animation or transparency. |
| BookWyrm | [`158bfdb`](https://github.com/bookwyrm-social/bookwyrm/commit/158bfdb9cc7222475631ca25c72616fbde3f6961) | Its delete redirect avoids returning a user to the just-deleted status page. Our FE already leaves the detail route before deletion and restores it on failure. |
| Bonfire | [`cafbb23`](https://github.com/bonfire-networks/bonfire-app/commit/cafbb23cffbe4dcbf40a391afff658e312c536a1) | Release version bump and generated localization metadata only. |
| Castling.club | [`9425d14`](https://github.com/stephank/castling.club/commit/9425d14be5c78941fbb4d5efecda6ee4dff34eb9) | No port needed: its seven-day npm age gate is already matched by FE Yarn's `npmMinimalAgeGate: "1w"`, and its Node 26 toolchain is already at our baseline. The head is dependency/toolchain maintenance, not a chess workflow change. |
| Discourse | [`11b28ab`](https://github.com/discourse/discourse/commit/11b28ab588ca741d7d52a10d916589a6618d22b1) | Alphabetically sorts non-DM chat channels within priority groups while keeping DMs by recency. Our timeline and group-feed ordering have different semantics, so no direct change. |
| Discourse ActivityPub | [`d89d1b0`](https://github.com/discourse/discourse-activity-pub/commit/d89d1b0131bbce4dc4102b1409f797be39b41961) | French client/server translation catalog maintenance only; no application or federation behavior to port. |
| dokieli | [`c7d4423`](https://github.com/dokieli/dokieli/commit/c7d44232164bbd1b9ffde58028473de04f69c404) | Gives the questionnaire-copy dialog location-specific translation keys; no matching questionnaire-copy workflow exists in our FE, so no change to port. |
| GoToSocial | [`d02dc15`](https://codeberg.org/superseriousbusiness/gotosocial/commit/d02dc1533a89aa71aed9235ececfc6676795693f) | Catches malformed JSON only in the admin ActivityPub-URL debug view; this is not the inbound federation path. |
| Gancio | [`f5fab32`](https://framagit.org/les/gancio/-/commit/f5fab326ead2826a669f4a5b37a2f8ca5510a610) | Private event metadata is for local synchronization and is neither displayed nor federated; no interoperable behavior to adopt. |
| Ghost ActivityPub | [`ac4c9df`](https://github.com/TryGhost/ActivityPub/commit/ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3) | Applied the privacy lesson to account-migration restart failures: expected client errors remain actionable; unexpected failures log only their reason type and return a generic 500 instead of serializing internal details. |
| WordPress ActivityPub | [`64be4fa`](https://github.com/Automattic/wordpress-activitypub/commit/64be4face5610b4535f4eb38fe0536779af85182) | The patch hides replies to remote-post records from WordPress comments feeds/widgets. Those are first-class social replies here, so applying this filter to our timelines would hide valid conversation. |
| Mastodon | [`2c540e4`](https://github.com/mastodon/mastodon/commit/2c540e458d6bb99ecb7729aec82078fc3dd2e175) | Changes Renovate scheduling for GitHub Actions and Docker updates only; no product or federation behavior to port. |
| Nostr NIPs | [`0b5532c`](https://github.com/nostr-protocol/nips/commit/0b5532c0355ab27f447e071a93c09cf3a2b4aad5) | Empty filter arrays already match nothing in `Pleroma.Nostr.Protocol`; the interoperability rule is satisfied, so no patch is needed. |
| Lemmy | [`714f08e`](https://github.com/LemmyNet/lemmy/commit/714f08ed806202a09559b293ab36489910f3bf8b) | Forbids unsafe Rust in its workspace. This language-specific lint has no equivalent Elixir construct to enable. |
| Manyfold | [`7a5411e`](https://github.com/manyfold3d/manyfold/commit/7a5411e5aa209aa5af19017f48a43edc7bfd5d8c) | Refactors upstream CI to share test setup across SQLite, PostgreSQL, and MariaDB. We support PostgreSQL only and already exercise migrations in our own release checks; no runtime behavior to port. |
| Fedify | [`756933d`](https://github.com/fedify-dev/fedify/commit/756933d07ed00530bfadf73e176563dcdeb4a7ed) | No port needed: queued inbox acceptance is signer-bound and revalidates authentication; actorless FEP-7aa9 requests use the same-origin fallback, and bounded DataIntegrityProof processing avoids remote context fetches. |
| NeoDB | [`7c83497`](https://github.com/neodb-social/neodb/commit/7c834971285b2cd243ae68ef6ccda018e267289b) | No port: authenticated recommendation-source selection and dismissed-item history are NeoDB-local product APIs, not federation behavior; their pagination adjustment has no directly equivalent endpoint in our current API surface. |
| NodeBB | [`900d99e`](https://github.com/NodeBB/NodeBB/commit/900d99ea5ff9010d3cc9ab8d5bb9282760408080) | Fixes NodeBB-specific server redirects for chats, posts, and topics; the FE uses client-side routes and has no matching helper behavior. |
| Misskey | [`8802b29`](https://github.com/misskey-dev/misskey/commit/8802b29c1336a29c39dfcdd98a1045b9bdef36e6) | Added an 8 MiB aggregate budget for pending mailbox terms alongside the existing message-count and single-frame limits. Focused Mix tests are blocked before project compilation because Windows lacks the POSIX headers required by `majic`. |
| Mutual-aid | [`4071d5d`](https://github.com/reconnexion/mutual-aid.app/commit/4071d5de07a7919fe61b39eea823df98f9793ee7) | Uses the same canvas-to-JPEG approach as ActivityPods, including flattening formats with transparency and animation; do not port as written. |
| PeerTube | [`1e499b1`](https://github.com/Chocobozzz/PeerTube/commit/1e499b13d1ef16d1be2b2707b3e09f750764c43f) | Synchronizes translation catalogs; no application behavior change to adopt. |
| Wanderer | [`298d336`](https://github.com/open-wanderer/wanderer/commit/298d3369354862d96bd1f769880a047ca90e2b2e) | Removes a PocketBase-specific current-month notification filter. Our notification API has no equivalent month cutoff. |
| Flohmarkt | [`87ac2c4`](https://codeberg.org/flohmarkt/flohmarkt/commit/87ac2c47de3eb2152b48bad1cb87e8b259c3d446) | Keeps the server-rendered `tag-cloud` element mounted when an item has no tags so Flohmarkt's tag-add UI can add the first one. This DOM fix does not map to our React client; no direct port. |
| Forgejo | [`ea9ae1e`](https://codeberg.org/forgejo/forgejo/commit/ea9ae1e174ac290febcd92f57e7a28ccb58262d0) | Improves Git LFS pointer diffs and file-view labels. Unfathomably does not render Forgejo repositories or Git LFS files, so no direct behavior to port. |
| Friendica | [`c0333d2`](https://github.com/friendica/friendica/commit/c0333d2a8776dd3287a0487723e15f0c9a12b687) | Moves CI/release add-on clones from the GitHub mirror to `git.friendi.ca`; this identifies the canonical add-ons host but changes no runtime federation behavior. |
| Friendica addons | [`d8d7740`](https://git.friendi.ca/friendica/friendica-addons/commit/d8d774098c61af126df4d29564555033b6749a23) | Skips non-string `to` values in the PubCrawl notifier. Our shared recipient normalizer recursively flattens nested lists and extracts string IDs, so the same array shape does not need this guard at that boundary. |
| Funkwhale | [`09016b2`](https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/09016b286c5ef876d1615b403783d4a8f7afa963) | Persian translation catalog update only; no application behavior to port. |
| Hubzilla | [`95a5766`](https://framagit.org/hubzilla/core/-/commit/95a57660bf2a51077140b067067ac32973dee9c9) | Version constant update from 11.4.1 to 11.4.2 only; no runtime behavior to port. |
| Hubzilla addons | [`ce153ff`](https://framagit.org/hubzilla/addons/-/commit/ce153ff6fe43bd21f08972acdd25e504bb6e2959) | Stops echoing a stored WebDAV password into its settings form and preserves the stored value on blank submission. Unfathomably has no WebDAV storage add-on or matching settings form, so no direct port. |

The Fedify queue/authentication and bounded-context paths were compared before
closing that disposition; the direct-request check alone was not treated as
proof. NeoDB's recommendation API was evaluated as a product-pattern idea and
rejected as unrelated to our federated discovery workflows. These distinctions
keep a partial match from being reported as a completed port.

## Refreshed heads still awaiting patch review

19 refreshed repository heads remain untouched:

Ibis, Iceshrimp JS, Mbin, Mobilizon, PieFed, Pixelfed, Postmarks, Sharkey,
snac2, WAFRN,
WriteFreely, XWiki ActivityPub, ZenPub, Streams, Takahē, Loops, Vervis,
Pleroma, and Iceshrimp.NET.

Next order: qualify the Misskey mailbox-byte budget and account-migration error
sanitization, then review the 19 untouched diffs in behavior/security priority
order. Repository-head retrieval and diff review must continue to be counted
separately.

## Continuation update: exact current heads reviewed after checkpoint

- Hollo current head `e1523e6f9971b35dbff27017fb4d8a2bfc9b1081` reviewed from its exact merge diff. The change replaces Hono server/static integration with `srvx`, adds request-draining shutdown, forwarded-header validation, and hidden-file/symlink containment. The BE uses Plug/Cowboy, `Plug.Static`, and its existing multipart parser; no concrete local defect or safe direct port was established. Disposition: no direct port.
- Mitra current head `94f86de087ed287cdca364af8e24fadcd8010dc5` reviewed from its exact diff. It changes only `FEDERATION.md`, describing automatic local FEP-044f quote authorizations. The BE already contains a dedicated quote-authorization lifecycle, including request/accept/reject/revoke and target-deletion revocation. This documentation-only commit adds no source behavior; full FEP conformance remains a separate qualification question. Disposition: no direct port.
- Scoped current-head review advances from the earlier 19/50 checkpoint to 31/50; 19 diffs remain. Hollo and Mitra were included in the stale head-only list and have now been removed. Fedify, Ghost, and NeoDB follow-up decisions are closed; Misskey mailbox-budget and Ghost error-sanitization qualifications remain. The review total is 21 actions (19 diffs plus 2 qualifications), not an additional repository count.
- No runtime source or changelog changed; no tests, build, synchronization, or deployment were performed.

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


## Continuation update - 2026-10-21 06:19:55 UTC

- Exact NodeBB head reviewed: `900d99ea5ff9010d3cc9ab8d5bb9282760408080` (2026-10-20). Its permanent-redirect/cache change has no direct local ActivityPub analogue.
- NodeBB chat edit/delete authorization commit `e717c3e94f4769400c37c6eda425dce719807df0` is already covered by local BE authorization: remote Update checks the stored object author, and Delete on a `ChatMessage` requires that author or an explicitly privileged local moderator. The deleted-chat raw-content issue is covered by local Tombstone content removal. No redundant patch was added.
- Count remains at the previously reconciled baseline of 46/50 current-head reviews, with 4 open. NodeBB is recorded separately until its identity against that 50-entry denominator is reconciled; it is not counted as a new numerator.
- Remaining qualification queue: 3 BE items (WebSocket mailbox byte budget, Ghost migration error sanitization, ActivityPub plain-text `name` preservation) and 1 FE action-bar delete-navigation integration item. The BE mailbox-budget test was attempted narrowly but did not reach ExUnit: Windows dependency compilation failed in `majic` because `arpa/inet.h` is unavailable. The earlier path-with-spaces Make issue was bypassed with a temporary `subst` drive, then that mapping was removed by the command's cleanup path.
- Broader, overlapping queues remain distinct: 52 behavior lanes (51 source-backed plus FediGroups behavior-only); one current source-head identity gap for microblog.pub; 1,412 historical rows still need stable SHA/review-receipt joins; 113/119 Mastodon 2025 rows remain open; and 206 Native API/UI candidates remain. These counts must not be summed.
- Next: reconcile the 4 open head identities, then qualify the 4 code items in a Linux-capable BE environment and a browser-capable FE environment. Preserve the current exact-head denominator until the NodeBB membership is proven.


## Commit audit continuation - 2026-10-21 06:29:22 UTC

- WordPress ActivityPub latest head reviewed at `64be4face5610b4535f4eb38fe0536779af85182`; six recent code commits patch-reviewed: reader comments feed, attachment extraction, well-known rewrite/excerpt handling, FeatureRequest collection ownership, IDN WebFinger, and handle path parsing.
- No redundant BE changes selected: `webfinger_subject/1` percent-encodes the userpart and IDNA-normalizes the host; `webfinger_host/1` strips path/query/fragment suffixes; `ArticleNotePageValidator.fix_attachments/1` bounds candidates, drops unusable media, retains safe overflow links, and has malformed/bounds tests; FeatureRequest inbox tests cover collection-owner matches and mismatches. WordPress comment-feed filtering is not a suitable behavior to copy into a federated social timeline.
- Mastodon latest head metadata is `2c540e458d6bb99ecb7729aec82078fc3dd2e175` (Oct. 20). Focused patches reviewed: media-hotkey crash guard, composer accessibility, and shift-click/menu event handling. The FE already exposes required/invalid/described-by semantics and validation focus. The local status media-hotkey path is a candidate for further direct review; no patch was made from partial evidence.
- PeerTube's latest ten commits are translation updates, with head `1e499b13d1ef16d1be2b2707b3e09f750764c43f`; no runtime behavior delta was identified from that metadata slice.
- GoToSocial current head `d02dc1533a89aa71aed9235ececfc6676795693f` is a debug-page JSON error guard. The recent IPv6 ACME fix is proxy/deployment-specific; FTS work overlaps existing PostgreSQL and Meilisearch paths. No direct port selected. GoToSocial session-auth changes require a separate boundary comparison before any port.
- Review progress remains unreconciled at 46/50 current-head reviews, 4 open. These additional project findings are not added to the numerator until their membership in the denominator is joined by exact repository/SHA.
- Separate backlogs remain: 52 behavior lanes; 1,412 unique historical commit identities with 1,404 lacking an indexed review pointer (not proof that all are unreviewed); Mastodon Oct. 13-20: 89/103 open; Mastodon 2025: 113/119 open; 206 API/UI candidates. Do not sum these overlapping corpora.
- The focused BE test attempt remains blocked before ExUnit by native dependency compilation (`majic` requires Unix `arpa/inet.h` on this Windows environment). No source code or changelog changed in this batch.

## Current-head continuation - 2026-10-21 21:51 UTC

- Recorded a fresh 54-ref HTTP snapshot in `UPSTREAM_MATRIX_HEADS_2026-10-21T2151Z_HTTP.csv`: 53 refs resolved; FediGroups remained behind its host's anti-bot interstitial. Three failures in the earlier 21:47 snapshot came from this audit controller's stale Forgejo/XWiki mapping, not missing repositories; the corrected snapshot resolves Friendica addons, Pleroma, and XWiki ActivityPub.
- Corrected `unfathomably-matrix-refresh-refs.ps1` to include Owncast and use the inventory's actual XWiki ActivityPub repository. The current Owncast head was captured; its latest change is a Go-only dependency security update and is not a BE/FE dependency to copy.
- Patch-reviewed current commits: GoToSocial `311cecaeb6e302509c847d20e21185a7ec41d28d` (same-host checks for dereferenced account/status identity URLs); Streams dev `d7cf0472b7fef9052600d6f20ed8822c2dc51735` (array normalization); Nostr NIPs `7b5ea85479c0b4efce3c246abefa1dae8f8f91e4` (optional slash-command spec); Mastodon `9390d7d2f285926260c3c5c0b4fd06c726aebc70` (scroll-list no-snippet propagation and horizontal overflow); dokieli `b0492f160aeb67b9cf8dec211c06e385aaa505df` (version metadata only); and Friendica `faf0ce587f0d8a289efd84b6ab997d956ccd0ea9` (GD decode memory budget).
- No product-code port was justified by these patches: the local ActivityPub path already enforces actor/object origin containment, while GoToSocial's broader all-URI same-host rule could reject legitimate cross-host attribution or canonical links; Streams' lossy first-array-element behavior is not a safe general replacement for the local ActivityStreams collection handling; NIP-CD is optional and Unfathomably has no command executor; Friendica's GD-specific memory estimate does not map directly to the Vips/blurhash path, which already has pixel and decode budgets; the remaining commits are presentation or version metadata changes without a demonstrated local defect.
- Confirmed the Iceshrimp.NET CA-certificate container change is already covered: the final BE runtime image installs `ca-certificates`. The local upload-serving symlink containment fix and regression test are also already present, so neither received a duplicate patch.
- The 206 figure is not a separate 206-row ledger. It is the open/revalidation view over the 1,412-row `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`.
- Matrix completion remains open. The refreshed source-ref coverage is 53/54; current-head patch dispositions still require exact joining to the canonical review inventory before changing the reconciled review numerator.

## Current-head continuation - 2026-10-21 (refreshed)

- Refreshed the matrix head receipt after correcting the Owncast and XWiki mappings: 54 refs resolved, 0 unresolved. This confirms reachable refs only; it does not mean all 54 patches have been reviewed.
- Patch-level dispositions from this continuation:
  - NeoDB source filtering and dismissals are already represented by the local all/following discovery source and bounded per-user dismiss/restore state.
  - ActivityPods profile-image compression overlaps the frontend's existing avatar resize path; do not add a second encoder without evidence of an uncovered upload workflow.
  - WriteFreely's DNS-rebinding defenses overlap existing public-address validation, redirect rechecks, onion-aware transport, and DNS rebinding/proxy-pin regression fixtures.
  - NodeBB's topic-tag hash access is specific to its Redis/storage model. Wanderer's removed calendar-month filter is absent from our notification query. Neither change is portable as written.
  - Bonfire and BookWyrm changes are localization updates. PeerTube is translation data. Pixelfed and Owncast changes are ecosystem-specific dependency/tooling updates. Manyfold's nanoid bump is a Ruby dependency. XWiki's head is release-version preparation.
  - Discourse's permalink resolver is a useful consistency pattern, but its server-rendered permalink endpoint has no direct FE equivalent identified in this pass.
  - Hollo's server-adapter patch merits a focused comparison of forwarded-host/proto trust behavior. Its static symlink and public-fetch safety areas overlap existing local guards; no adapter replacement was selected.
- No runtime source change was selected from this tranche. Continue patch review against the refreshed heads, including refs whose repository-specific patch endpoint was unavailable; do not count those as reviewed.
