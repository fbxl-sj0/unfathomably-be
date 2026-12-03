# Additional Matrix Head Reviews, 2026-10-21

This supplement records exact current-head reviews completed after the
WAFRN/Hollo review. These dispositions do not close the matrix-wide audit.

## Castling.club

- Reviewed merge `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` (PR #16,
  dependency upgrades). Its tree diff adds `.npmrc` `min-release-age=7`,
  alongside dependency and toolchain updates. The patch body identifies the
  dependency-upgrade commit `68ae19a97f116f93e903f5d68a03b4dd71703275`, the
  second parent of the merge.
- The canonical FE's effective Yarn 4.18.1 configuration currently reports
  `npmMinimalAgeGate=10080` minutes (seven days), so equivalent protection is
  active in this environment. The checked-in origin of that effective value
  was not established in this review; do not claim that this audit added or
  independently verified a portable repository setting.
- No source or dependency change made.

## Mutual Aid

- Reviewed `4071d5de07a7919fe61b39eea823df98f9793ee7`, which compresses large
  uploads by decoding them to canvas and re-encoding JPEG on a white canvas.
- Not copied to general social uploads: this discards transparency, changes
  formats, and can reduce image quality. Existing backend image limits and
  metadata protections are the safer analogue for resource control.

## NeoDB

- Reviewed `7c834971285b2cd243ae68ef6ccda018e267289b`. It adds a
  recommendation-source filter and a paginated dismissed-item history, and
  computes page counts from the request's effective page size.
- The source filter and dismissal history have no direct equivalent in the
  current Worlds group/source catalog; no recommendation API was invented as
  part of this compatibility pass.
- The page-size lesson is already represented by the separately recorded
  local NeoDB pagination repair and its request-level regression. That repair
  remains unqualified because the Windows build lacks the vendored `magic`
  dependency's `arpa/inet.h`; no duplicate patch was made here.

## Discourse ActivityPub

- Reviewed `d89d1b0131bbce4dc4102b1409f797be39b41961` through the GitHub API.
  The commit updates French locale strings only, including translations for
  existing authorization and signature-validation errors. No protocol or
  product behavior changed.

## Mbin

- The stale matrix URL pointed at Codeberg; the project's official repository
  is `MbinOrg/mbin` on GitHub. Reviewed `9597a5d3685e0e79e538a61fb0b69816da9c852a`
  from that canonical source.
- The change consolidates layout declarations into shared SCSS utility classes
  and adds notification id/status data attributes used by expanded functional
  tests to compare rendered rows with database state, including read/clear
  isolation between users.
- The CSS/Twig utility refactor does not map directly to the React FE's current
  component/style system. The testing invariant is already covered at the
  application/API layer; no product source change was justified.

## Iceshrimp.NET

- Official Forgejo shows current `dev` head
  `6ec06d40161368f358826e81621e5398a87aa09f`, titled
  `[docker] Also patch ca-certificates for non-CI builds`.
- The commit detail and patch endpoints were not accessible through the
  available Forgejo/API paths. The current Dockerfile view shows
  `apk add --no-cache --no-progress ca-certificates` in the runtime image.
- The canonical BE Dockerfile already runs `apt-get update` before installing
  `ca-certificates` in both builder and runtime stages, so the visible
  operational requirement is already met for Debian-based builds. No code
  change was made; treat the exact Iceshrimp hunk as not patch-reviewed until
  the Forgejo diff becomes available.

## Hubzilla Addons

- The official `hubzilla/addons` repository's `master` head is
  `d8d774098c61af126df4d29564555033b6749a23` (`Fix PHP fatal error`). The
  `pubcrawl_notifier_process/` change skips non-string members in the
  ActivityPub `to` recipient array before comparing them with the Public URI,
  avoiding a PHP fatal error observed with malformed recipient data from
  Forte.
- Local regression coverage already accepts a scalar `to` field and rejects
  missing recipients in a private Announce path. It does not establish what
  happens when a valid recipient list contains a nested/non-string entry.
- No local behavior change is made in this slice. The exact local path from
  incoming validation to recipient fanout remains to be traced; silently
  dropping malformed addressing could change visibility or delivery.

## Qualification boundary

- No tests, build, lint, source synchronization, or deployment ran in this
  review. The Yarn configuration query was read-only; its value was 10080.
- Matrix-wide head refresh, exact predecessor-receipt reconciliation, and
  remaining patch reviews are still open.

## Additional current-head patch review: Hubzilla, BookWyrm, WordPress ActivityPub

### Hubzilla Addons: malformed ActivityPub recipients

- Reviewed official hubzilla/addons master commit
  d8d774098c61af126df4d29564555033b6749a23 (2026-09-08), which skips
  non-string members of an incoming to array before comparing recipient
  values. This prevents a PHP type error on malformed recipient data.
- Tracing the ArticleNotePage wire schema confirmed that it uses the local
  Recipients type. Recipients.cast/1 filters invalid array members while
  retaining valid ObjectID recipients, matching the upstream guard without
  requiring a behavior change.
- Added regression coverage for mixed valid and malformed to/cc array members.
  The valid recipient remains addressed; malformed slots are discarded.
- Source: https://framagit.org/hubzilla/addons/-/commit/d8d774098c61af126df4d29564555033b6749a23

### BookWyrm: serialize concurrent object conversion

- Reviewed BookWyrm PR #4067, merged as commit
  b956391bd3ababe57aafd8e251b0b1fe7c876c62. It adds a Redis-backed
  per-object lock around ActivityPub deserialization and persistence to avoid
  duplicate records under concurrent delivery.
- The local object insertion path already handles uniqueness races by
  returning the persisted winning object (lib/pleroma/object.ex, around
  lines 83-93). A distributed lock would duplicate that guarantee while
  adding lock expiry and Redis availability concerns, so no port is justified
  from this patch alone.
- Source: https://github.com/bookwyrm-social/bookwyrm/pull/4067

### WordPress ActivityPub 9.3.1: proxy host and reader authorization

- Reviewed PR #3719. It only lets X-Original-Host influence signature
  verification when it matches a host configured for the WordPress site;
  otherwise the request's actual Host is used. The local signature code
  requires Host among legacy signed headers and does not use X-Original-Host;
  no code change is needed.
- Reviewed PR #3717. It adds an explicit logged-in check before comparing
  reader-feed ownership because WordPress maps anonymous users and its blog
  actor to ID 0. That is WordPress-specific, and no equivalent anonymous
  account-ID behavior has been demonstrated in this backend; no direct port
  is justified.
- Sources: https://github.com/Automattic/wordpress-activitypub/pull/3719
  https://github.com/Automattic/wordpress-activitypub/pull/3717

Qualification remains unchanged. These are patch-level dispositions, not
matrix completion or deployment claims.

### PeerTube: cross-origin Update authorization and inbox compatibility

- Reviewed PeerTube security advisory GHSA-g9p4-f7h8-hc86 (CVE-2026-73090)
  and upstream fix 63d487d2a4a2a0e36af8c0ccb888cd23725bf7f2. The vulnerability
  allowed a validly signed remote actor to rewrite another host's federated
  video; the fix checks that the signing actor URL and Video ID share a host
  before updating.
- The existing local regression suite at
  test/pleroma/web/activity_pub/object_validators/peertube_video_update_test.exs
  exercises a forged Update actor against the fetched canonical video and
  asserts rejection. Existing source/changelog state already includes the
  remote Update actor-authorization repair. No additional runtime patch was
  justified from this advisory.
- PeerTube 8.3.0 release notes also list delivery support for peers without a
  shared inbox. The release-note behavior is recorded as queued for patch-level
  review; no code change is claimed from the release note alone.
- Sources: https://github.com/Chocobozzz/PeerTube/security/advisories/GHSA-g9p4-f7h8-hc86
  https://github.com/Chocobozzz/PeerTube/commit/63d487d2a4a2a0e36af8c0ccb888cd23725bf7f2
  https://github.com/Chocobozzz/PeerTube/releases

The mixed-recipient wire regression test added in this audit has not been run.

#### PeerTube shared-inbox follow-up

- Correction to the preceding queue note: the exact 8.3-era delivery change is
  commit ee6e7bad63891c666a5241b09ac8a36b7c56dd1c. It selects
  COALESCE(sharedInboxUrl, inboxUrl) for accepted followers, preserving
  individual inbox delivery when the shared inbox is absent.
- A related PeerTube commit,
  47581df0737ebcc058a5863143c752f9112a4424, makes sharedInbox optional,
  accepts Service and Organization actors, and normalizes an actor with no
  url by using its id.
- Local publisher tests assert the individual inbox is selected when
  shared_inbox is nil; local actor profile validation tests include Service
  and Organization. Those behaviors need no port. Whether the actor profile
  path consistently substitutes id for a missing url remains unverified and
  stays open.
- Sources:
  https://github.com/Chocobozzz/PeerTube/commit/ee6e7bad63891c666a5241b09ac8a36b7c56dd1c
  https://github.com/Chocobozzz/PeerTube/commit/47581df0737ebcc058a5863143c752f9112a4424

## 2026-10-21 follow-up: NodeBB inbox-origin and private-chat guards

Reviewed NodeBB v4.14.9/v4.15.0 ActivityPub fixes: array-valued `attributedTo` is rejected when used for inbox-origin authorization, and private-chat authorization is enforced at the private delivery boundary. This is not permission to reject array-valued `attributedTo` globally: Unfathomably accepts PeerTube video attribution containing both a channel Group and a Person, with a local representation test that normalizes the author correctly. The local origin-authority test exists, but the evidence gathered in this slice does not prove it covers the exact inbox-origin array case. Disposition: compatibility constraint confirmed; exact local security equivalence remains open; no source patch applied without a precise matching insertion point and regression case. Bonfire hidden-recipient Delete and Link-shaped actor image findings also remain open for a privacy-safe local trace.

Source references: https://github.com/NodeBB/NodeBB/releases/tag/v4.15.0 ; https://github.com/bonfire-networks/bonfire_federate_activitypub/commit/61db7ab40b9bc1049fb180447d4ec736f16eff5c ; https://github.com/bonfire-networks/bonfire_federate_activitypub/commit/6251654d633b22fbb598eb2ff2015b3d1bf86492
## 2026-10-21 follow-up: Misskey and Friendica current federation notes

Misskey 2026.10.1-alpha.0 documents a local-only custom-emoji restriction for reactions to remote renotes. The local Pleroma emoji registry inspected in this slice has no local-only metadata, so the policy cannot be safely transplanted as a shortcode-only rejection; implementation would require a deliberate metadata and API model, not a federation patch. Friendica 2026.08-rc documents partial FEP-3b86 Activity Intents and FEP-5feb search-indexing consent. These are specification leads, not evidence of a newly reviewed commit; direct comparison with local WebFinger and actor-indexability behavior remains open. BookWyrm documentation/issues were observed but no current commit-range disposition is claimed in this slice. No runtime code changed; no test, build, or deployment was run.

Sources: https://github.com/misskey-dev/misskey/releases/tag/2026.10.1-alpha.0 ; https://github.com/friendica/friendica/blob/2026.08-rc/FEDERATION.md ; https://github.com/bookwyrm-social/bookwyrm/blob/main/FEDERATION.md
## 2026-10-21 follow-up: FEP-3b86 local parity confirmed

Friendica 2026.08-rc lists partial FEP-3b86 support for Follow and Create. Local `Pleroma.Web.WebFinger` already publishes Follow and Create intent relations, and `test/pleroma/web/web_finger_test.exs` contains a focused assertion for both templates. The Follow template routes into the authenticated remote-interaction flow; the Create template uses the local share workflow. Local routing evidence shows the existing interaction controller is specifically a follow workflow, so Like and Announce intents were not advertised without dedicated action handling. Disposition: no patch needed for the two supported intents; broader Activity Intents remain explicitly partial. This is source/test inspection only; tests were not run.

Source: https://github.com/friendica/friendica/blob/2026.08-rc/FEDERATION.md ; https://helge.codeberg.page/fep/fep/3b86/
## BookWyrm current-head slice (2026-10-21)

- GitHub API current-head sample: `45c86b12d347` (2026-10-21T16:46:21Z). Reviewed the newest merge set including #4225, #4223, #4240, #4244, and #4245; locale/Crowdin updates have no direct source change to carry over.
- #4067's per-object serialization addresses duplicate related-book creation under concurrent ActivityPub deserialization. The local book shelf already serializes same-reader/book writes; this slice also found that `WorldObjectState` only row-locked existing rows. Added a PostgreSQL transaction-scoped advisory lock keyed by user and object URI around both put and remove, closing the concurrent first-insert/update race.
- BookWyrm list search/sort is not a direct missing feature: the FE already searches/filter saved Worlds entries and searches/pages the native book catalogue. #4240 counts distinct rated users for a BookWyrm-specific landing-page ranking; no equivalent ranking endpoint was identified, so no unrelated ranking feature was added.
- #4244 redirects away from a deleted status detail page. Local status actions already carry a `leaveStatusDetail` branch; a focused route behavior check remains pending before declaring exact parity.
- #4245 updates BookWyrm's Python `aiohttp`; it is not a direct dependency change for the Elixir/TypeScript BE/FE.
- BookWyrm remains partially audited: current-head sample reviewed, but its full merged commit range and #4244 route behavior are not closed. No test, build, or deployment receipt is claimed for the new advisory lock.

## Additional current-head scan (2026-10-21)

- Bonfire ActivityPub bridge remains at the reviewed #6251654 nested Link actor media parsing and #61db7ab group Delete fanout changes; no new unreviewed head in this sample.
- NodeBB head `acca7f3471ab` stores tags in the topic hash; adjacent commits are test/container maintenance. No AP wire change or safe port identified in this sample.
- PeerTube head sample is translation-only.
- Friendica #16362 rejects GD decode when declared dimensions exceed remaining memory for two bitmaps; our media-transform path uses a separate ImageMagick/isolated pipeline with explicit memory, scratch, output, and timeout bounds, so no duplicate GD-specific helper was added. #16363 changes group timeline paging IDs; #16365 repairs release-branch synchronization CI. A local timeline analog has not yet been fully checked.

## Security and media follow-up (2026-10-21)

- WriteFreely commit `b7f9d20cdd87` hardens federation against IPv6 transition-address bypasses and DNS rebinding by checking embedded IPv4 plus validating connection-time destinations/redirects. The local public-address policy already rejects or inspects 6to4, Teredo, IPv4-mapped/translated, and NAT64 ranges; public-only requests revalidate redirects, and direct Finch requests dial the selected numeric address. No duplicate network-policy patch was warranted.
- GoToSocial PR #5069 additionally checks host consistency among the requested URI, returned ActivityPub ID/URL, actor, and `attributedTo`. This is a distinct content-identity invariant from destination SSRF protection. It remains a high-priority local comparison item; no blanket host check was added without resolving valid cross-host canonical/profile URL behavior.
- Mobilizon commits #2106 and the media-downloader timeout update address unavailable remote profile pictures and slow remote media. Its 30-second request timeout plus five retries could amplify load against unresponsive peers; Unfathomably's remote cooldown, negative caching, bounded worker timeouts and media proxy path make a blanket retry increase inappropriate.
- Pixelfed's Oct 21 head contains a Livewire patch-level lockfile bump, a pinned CodeQL action update and the 0.15.2 version bump; no transferable federation behavior was identified.

## 2026-10-21 current-head refresh: GoToSocial

Official Codeberg `main` head was `311cecaeb6e302509c847d20e21185a7ec41d28d`.
The patch-level refresh covered the latest federation/security PR and adjacent
current-head changes:

- PR #5069 merged at `e30b33ee92836c382ce52fa6f8467c1a8357e232`, with follow-up
  `8ea0a61e67f50a5b32940d14a86814cd9079a890`; branch merge head
  `311cecaeb6e302509c847d20e21185a7ec41d28d`. It validates host consistency
  among dereference URI, canonical ID/URL, and attributedTo, with malformed
  error classification. The local path already enforces requested/canonical
  object identity, final-response origin containment, IDNA-normalized origin
  comparisons, and Create actor/object-origin plus actor/attributedTo matching.
  No blanket host check is copied: it would reject supported cross-host Group
  attribution and legitimate canonical/profile URLs.
- PR #5062 `a4049610214daf5ac5b842788ecd5e0efc0570f2` catches invalid JSON in
  GoToSocial's admin AP-URL debug panel. No equivalent local admin panel was
  found in this review; no port selected.
- PR #5061 `a4240b1680850767bf0c51d2945880da99ee7ab3` adds a start log before a
  GoToSocial migration empties a mentions column. Its migration lifecycle is
  not analogous to a local bounded Oban cleanup worker; no runtime change.
- PR #5060 `a2de1fea971a8f43c2138ec99b274a2c55f4195e` plus gofmt follow-up
  `a83609390801394899e7e747ff9c181e2d443003` uses `net.JoinHostPort` for
  IPv6-safe ACME binding. The deployed TLS endpoint is Caddy-owned; no BE
  listener conversion is appropriate.
- PR #5066 `94b4d82b13406ceba6dc69575de6fcfb3aec8df3` changes Go, Alpine, and CI
  image versions, with no Elixir/Node dependency analogue.
- Search/FTS commit `49d891062d746a17654f364b3b914b72bd393104` remains covered by
  `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_GOTOSOCIAL_FTS.md`; its safe
  PostgreSQL search/index changes are already implemented. No new product
  source change was selected from this GoToSocial refresh.

This closes the listed GoToSocial current-head patch sample, not its full
historical commit range or the wider matrix. No tests, build, lint, changelog,
FE synchronization, or deployment were run in this review slice.

## Friendica group pagination cursor repair - 2026-10-21

Friendica PR #16363 (`239565c3e5cfe5e1b7500128f5860c2477e106de`) keeps the
pagination identity of the raw query row separate from deduplicated visible
objects. The local group-status endpoint had deduplicated Create/Announce
envelopes before constructing Link headers, allowing a repeated envelope to
move the cursor and replay or skip a row. The endpoint now preserves the raw
fetched page for pagination headers and deduplicates only the rendered status
list. Added a focused regression for duplicate envelopes, the `max_id` Link,
and continuation to the older post. This is a source/test/changelog edit only;
no test, build, lint, FE sync, or deployment is claimed.
