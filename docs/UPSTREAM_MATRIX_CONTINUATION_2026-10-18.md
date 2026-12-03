# Upstream matrix continuation - 2026-10-18

## Ledger source correction - 2026-10-21

The recovered-baseline note below that treated
`UPSTREAM_MATRIX_WINDOW_2026-10-01.csv` as a separate artifact is superseded.
It is the underlying 1,412-row ledger for the 206 open/revalidation count
summarized in `UPSTREAM_MATRIX_AUDIT_STATUS_2026-10-20.md`; no separate
206-row file is required. Reconcile candidates by repository, full SHA,
disposition and accumulated evidence. Do not infer the 206 row identities
from the raw `_open`/`_pending` suffix totals alone.

## Recovered baseline

- The saved audit state attributed the 1,412-row, 1,206-dispositioned / 206
  open-revalidation view to `ledger-native-api-ui-3712.csv`, with historical
  SHA-256 `3ed44dece5093f405ca0a1d70b42c7f1c29a3ab7fbdf00637a9dc0ca7416f2c2`.
  The user clarified on 2026-10-21 that the underlying ledger is
  `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`; the 206 is its open/revalidation
  count, not a separate row file. Use repository, full SHA, disposition and
  accumulated evidence to revalidate owners. Raw `_open`/`_pending` suffixes
  alone do not reproduce the 206-owner view.
- The earlier claim that the window CSV was a separate artifact is withdrawn.
  The historical hash above belongs to the previously named ledger snapshot;
  it is not asserted as the current CSV hash. No owner-level 206 identity set
  is claimed until exact row reconciliation is complete.
- `FEDERATION_TESTING.md` describes 52 execution lanes and a 53-entry source
  census. The 2026-10-18 lane reconciliation records 52 source heads resolved;
  the hosted FediGroups source mapping remains unverified.
- Owncast reconciliation is complete: the Pleroma working copy and canonical
  BE smoke and browser-workflow harnesses are byte-identical. Stock 0.3.0's
  Owncast-only featured-stream restriction is the correct allowlist behavior.
- The Pleroma matrix mirror now contains the canonical ActivityRelay and
  Smithereen smoke lanes and wide runner; the replaced August runner is
  preserved in the dated state backup.
- Migration protection, guardians, supervisor deadlines, and protected DDL
  remain under the separate Dot-owned task. This audit does not alter them.

## Findings reviewed in this continuation

- Fedify `ae36326a317b3782fcc80497610dadcbecab9ffe` checks contexts linked from
  context documents. Unfathomably intentionally does not fetch remote
  JSON-LD contexts or proof URLs; adding that fetch path would introduce an
  SSRF surface. No behavior change was made for this commit.
- BookWyrm PR `#4148` adds authorization checks around reactions and ownership
  of mutable records. Unfathomably already checks visibility for repeat,
  favorite, and unfavorite; `unrepeat` was missing the same target visibility
  check and now returns not-found for an inaccessible target. This patch is
  not yet qualified.
- WordPress ActivityPub commits `901b67e0444f260333205d8e916f2d4941082536`
  and `6e1a605267cfd108d68dc2f8714668386dd3f234` cover acct-host extraction
  and well-known rewrite anchoring. The acct-host behavior exposed a local
  WebFinger gap and is now normalized without changing the full acct resource.
  The rewrite finding is documented only for the explicitly inspected local
  WebFinger route; no broader route claim is made.
- Mobilizon's canonical Framasoft path redirects to `kaihuri/mobilizon`; the
  `main` branch head returned by the GitLab API was
  `f2590486f6ee056f01fa05412a16f9a08c65357e` (2026-09-30). Twelve commit
  summaries and five relevant diffs were inspected. The media downloader's
  longer timeout and bounded retries were not copied: our proxy/warming path
  has different streaming and concurrency controls. The event-picture change
  that removes media ownership validation is explicitly not adopted. The
  partial rollback preserving `todos_url` has no matching local `todos_url`
  implementation to transplant.
- Bonfire commit `30ede37d5faee0db792ede9edb74af22e3d56c86` adds the SKOS
  `narrower` JSON-LD term, alongside CI, dependency, and container shutdown
  changes. Current BE already defines `broader`, `inScheme`, and `narrower` in
  its outbound JSON-LD context, and its test asserts the `narrower` IRI mapping.
  Group actor fields do not advertise a `narrower` value; no nested topic/group
  relation is modeled locally, so pointing it at the outbox would overstate the
  data. The vocabulary-mapping change is already covered; no additional runtime
  patch is justified. Commits `1656458` and `76b19c84` are CI-flavour/dependency
  and release/dependency maintenance, respectively.
- Wanderer commit `0f29311ce049079284965f72432aaf3b25ff08b7` keeps
  single-item attachments as arrays on outbound JSON and accepts a bare
  attachment object on inbound trails, photos, GPX files, and list avatars.
  The local validator dropped bare-object attachments, so it now wraps only a
  map-valued attachment as a one-item list before existing validation; other
  malformed non-list values remain rejected. A focused regression test was
  added but has not yet been run.
- Hubzilla commit `a0f6f8a33ff5bc4cd996c37b3950d56f68f93a40` accepts avatar
  Link objects through either `url` or `href`. The local actor normalizer has
  the corresponding `href` handling, and
  `test/pleroma/web/activity_pub/activity_pub_test.exs` already exercises an
  actor `icon` with `type: Link` and `href`, then asserts the normalized avatar
  URL. No duplicate patch was made. Hubzilla's `1fbed78` filters deleted Zot
  location records, while `d6052cb` changes Zot channel SQL ordering; neither
  is directly portable to our ActivityPub actor model or query semantics.
- Streams' active `dev` branch is at `d7cf0472b7fef9052600d6f20ed8822c2dc51735`
  (2026-08-23), while `release` is at `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`
  (2026-08-14). The reviewed object-array fix preserves array-valued verbs but
  reduces an array-valued object to its first item. That behavior is not copied
  because it can discard additional objects; our receiver's collection
  semantics need a separate patch-level comparison. The adjacent loop-breaker,
  content-conversion, and Friendica unclosed-list changes remain screened but
  not fully compared with local code.
- Flohmarkt's current `master` head is
  `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (2026-09-10). Its latest commit
  was subsequently compared with its parent through the official repository
  API. It keeps the tag-cloud container in the item page even when no tags
  exist, so the client can append the first tag. The local marketplace audit
  covers discovery but not this item-editing interaction, so no equivalent
  local defect is established and no patch was made. Other Flohmarkt commits
  in this window remain summary-screened, not patch-reviewed.
- Takahē's default-branch API returned no commit newer than
  `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` (2024-08-28) in the queried
  history window. snac2's default branch has current October 2026 changes,
  including quote-posting one's own posts and Mastodon poll voting fixes, but
  only metadata was screened because Codeberg patch retrieval timed out.
- Forgejo's current `forgejo` branch is active through 2026-10-18. This remains
  a monitored experimental lane; the current head summaries are screened, but
  no commit has yet been promoted to a patch-level Unfathomably finding.
- The NeoDB language-workflow finding is reflected in the native object
  composer and BE resource-language mapping. Book and NeoDB text language now
  follows the selected language rather than a hard-coded or absent value.

## Source changes in this batch

- Added selected-language input for book and cultural catalogue posts in the
  FE composer, with draft restoration and submitted language.
- Passed that language into BE activity construction and mapped book language
  to ActivityStreams `inLanguage`.
- Added the missing visibility guard to `unrepeat`.
- Normalized a single ActivityPub attachment object before normal attachment
  validation; malformed scalar attachment values remain discarded.
- Normalized the host portion of WebFinger acct handles containing a path,
  query, or fragment while preserving the complete account resource.

These BE/FE changes are present in the canonical source trees and changelogs,
but have not yet been tested, built, deployed, or live-verified. No historical
ledger rows are marked closed by this continuation.

## Remaining reconciliation

- Recover or regenerate the exact 1,412-row ledger from its saved checksum and
  owner-closure evidence before advancing its closure count.
- Reconcile the 206 API/UI owner count against the 2026-10-01 matrix window
  CSV by exact repository/SHA and accumulated row evidence; no separate
  candidate file is needed.
- Continue patch-level review across all 52 lanes; metadata-only screens do not
  count as completed reviews.
- FediGroups source identity and Owncast lane scope were reconciled on
  2026-10-18: treat FediGroups as a hosted service-behavior target without an
  independently verified implementation repository; keep canonical BE's
  broader wide-runner coverage authoritative.
- After the source batch is complete, run focused qualification, synchronize
  canonical FE/BE outputs, and deploy only through the established HA release
  workflow.

## Reconciled Owncast baseline

- Both smoke harnesses pin `owncast/owncast:0.3.0`. The workspace copy had
  retained limitation text for 0.2.5, so it was stale relative to the image it
  launches. The workspace harness now matches the canonical BE harness.
- Owncast 0.3.0 adds featured streams. The direction is asymmetric: an
  ActivityPub directory can follow an Owncast server and receive its live and
  offline signals, but Owncast only permits featuring peers that identify as
  Owncast and advertise featured-stream capability in NodeInfo. Therefore the
  test should report that Unfathomably cannot be featured by stock Owncast; it
  should not claim the 0.3.0 release lacks server-linking entirely.
- Evidence: [Owncast v0.3.0 release notes](https://github.com/owncast/owncast/releases/tag/v0.3.0),
  [Owncast federation behavior](https://github.com/owncast/owncast/blob/develop/FEDERATION.md),
  and [featured streams documentation](https://owncast.online/docs/social/featured-streams/).
- The allowlist semantics are now reconciled against upstream documentation.
  The smoke harness itself has not been rerun in this batch, and the change
  affects no live BE or FE behavior.

## snac2 recent patch review

- `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` recognizes snac's literal
  `RE: https://...` convention when the linked object belongs to the posting
  account, then adds `quoteUri` and `quoteUrl` to the outgoing object. This is
  an authoring shortcut, not a new ActivityPub quote wire format. Unfathomably
  already consumes the quote fields and permits quoting an eligible own public
  post subject to the target's interaction policy; no equivalent change was
  selected.
- `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` replaces C `atoi` parsing of a
  JSON vote-choice value with snac's typed JSON-number accessor. The local
  Mastodon poll endpoint declares `choices` as an integer array and validates
  every index against the poll options before creating answers. No matching
  type-confusion or coercion defect was established.
- Sources: [snac2 self-quote commit](https://codeberg.org/grunfink/snac2/commit/8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e),
  [snac2 poll-voting commit](https://codeberg.org/grunfink/snac2/commit/f4d4718b3533ef28b7570d1299f3eb4dd55a9df3).
- These patches were compared against their parent revisions through the
  project's official repository API. No product code or changelog change was
  needed; the overall matrix audit remains open.

## FediGroups source attribution reconciliation (2026-10-18)

- The official FediGroups help and home pages describe a hosted service whose groups are created after manual review and whose bot shares public posts mentioning a group: [help](https://about.fedigroups.social/help), [home](https://about.fedigroups.social/).
- `MightyPork/group-actor` describes itself as an independent, self-hosted approximation using ordinary Mastodon-compatible accounts and bot automation: [repository](https://git.ondrovo.com/MightyPork/group-actor). It is not evidence of the hosted FediGroups service's source repository.
- No official source-repository attribution was found. Keep the FediGroups source mapping unresolved; do not count a source head for it or substitute the similarly named project.
- This reconciles provenance only. The matrix remains at 52 behavior lanes, 53 source-census entries, and 52 resolved source heads; no backend or frontend behavior changed and no release/deployment is implied.
## BookWyrm patch-level review (2026-10-18)

Reviewed the actual file diffs for [last-edited](https://github.com/bookwyrm-social/bookwyrm/commit/67adbe9d5a98f271975753a6f38fdc6624cda7bb), [fewer-scan-tasks](https://github.com/bookwyrm-social/bookwyrm/commit/4fd70d48b595689748c1b0e768d40b35b81f6aa9), [user-search](https://github.com/bookwyrm-social/bookwyrm/commit/332c89dd3e1c092226b52b4713dca1964ddc4a87), and [VIAF mapping](https://github.com/bookwyrm-social/bookwyrm/commit/9afed56ebf71f8457e42611ed4eb7f6c23378e7d).

- `last-edited` records the editor on mutable Work, Edition, and Series catalog forms. Unfathomably's book workflow publishes and shelves federated ActivityPub objects rather than maintaining shared mutable catalog rows, so adding this field would imply a different data model and is not a safe narrow backport.
- `fewer-scan-tasks` limits Django save/broadcast/duplicate-scan side effects while edition ranks are recomputed. Our native book objects do not use that edition-save lifecycle; no corresponding local defect was established.
- `user-search` prioritizes an exact `@handle` match in BookWyrm's local-user-only search. Unfathomably's account discovery intentionally resolves remote actors too, so changing that shared endpoint to local-only semantics would regress federation discovery. No port.
- `VIAF mapping` normalizes the external VIAF identifier across BookWyrm's author ActivityPub type and Inventaire connector. That is a worthwhile future author-catalog feature, but the current local book workflow has no author identity resource to attach it to. Defer until such a resource exists rather than silently dropping the identifier into an unrelated status extension.
- These four commits are patch-reviewed, with no direct behavior change applied. The source-head inventory remains 52 resolved heads; patch review does not change source provenance counts.

## Forgejo patch-fetch status (2026-10-18)

- Candidate `0475ce4868b9110dd69c7e4a4f24d37ff5fd1e10` was previously metadata-screened as a toast-module TypeScript migration. The attempted Forgejo API endpoint returned HTTP 404, so its patch has not been reviewed. Treat this as a fetch-route/identity issue, not evidence that the commit is absent; do not count it as patch-reviewed.
## Current-window peer patch screens (2026-10-18)

### WordPress ActivityPub

Reviewed the primary-source patches for [anchored well-known routes and excerpt handling](https://github.com/Automattic/wordpress-activitypub/commit/6e1a605267cfd108d68dc2f8714668386dd3f234), [feature-request ownership](https://github.com/Automattic/wordpress-activitypub/commit/b9ba47b1b02981ab885d4e9994ae502637523cbe), [handle host path parsing](https://github.com/Automattic/wordpress-activitypub/commit/901b67e0444f260333205d8e916f2d4941082536), [internationalized WebFinger handles](https://github.com/Automattic/wordpress-activitypub/commit/1092ffbf5538d8aa3ac76a7dcadc1b406ad08b76), and [quote-request ownership](https://github.com/Automattic/wordpress-activitypub/commit/cbe134209a483c3b78f6ea64cbd057fe50931cc9).

- The approval patches fetch the referenced collection/post and verify both canonical object identity and `attributedTo` ownership before accepting; same-host membership or the request's embedded copy is insufficient. Failed fetches are not converted into approvals. This is a useful security invariant for any future Unfathomably request/approval surface, but this review did not establish a matching local endpoint, so no security defect or port is claimed.
- Their WebFinger work treats handle parsing, Unicode username matching, RFC 7565 percent-encoding, IDNA host folding, and domain-block checks as one boundary. A path suffix must not become part of the host used for a block decision. This is recorded as a local comparison candidate, not yet a verified Unfathomably defect.
- Anchoring literal `.well-known` rewrite routes avoids wildcard matches; the summary changes also use WordPress excerpt filters so content hidden by site filters does not leak into federated summaries. These are framework-specific and did not identify a direct Pleroma code change in this patch pass.
- Result: upstream patches reviewed; local analog investigation remains open for IDN/path-boundary handling and quote/feature request ownership. No source change or changelog entry made.

### Bonfire and PeerTube

- Bonfire commits `dd22a0f791a6dcc88ce15f1945339515bb44146` and `83e542af20d7d56e8a9424cbfa6875e80c02b0e6` change generated localization/context references, not group protocol behavior. Commit `093afca8984b47a72e612d5cad362b6aeaf18f25` adds coordination-flavour configuration and ValueFlows navigation/widget defaults; its sample per-activity creation labels/components are commented out. It is configuration evidence, not an implemented workflow to port.
- PeerTube's commits in the 2026-10-11 through 2026-10-18 window are translation updates only; no functional patch was available in that window.
- Neither screen changes the source-head count or implies runtime qualification.
### WordPress authorization comparison: local coverage found

- The local `Pleroma.Web.ActivityPub.ObjectValidators.QuoteRequestValidator` requires the fetched instrument object's canonical `id` to equal the requested instrument URI, verifies `actor` and any `attributedTo` author include the requester, and checks the quote target. `test/pleroma/web/activity_pub/object_validators/quote_request_ownership_test.exs` rejects canonical-ID substitution and another author's object while allowing co-authorship containing the requester.
- The local FeatureRequest path is covered by `test/pleroma/feature_authorization_test.exs`, including rejection when the fetched collection is attributed to a different actor; its validator also restricts targets to active local actors.
- Therefore the WordPress feature/quote ownership commits do not expose a missing local authorization check and need no port. The comparison is closed for those invariants.
- Local WebFinger has A-label domain conversion and tests for punycoded domains. Full parity with the upstream Unicode-handle, Unicode-domain, and path-suffix cases is not established by this inspection; retain that as an open comparison, not a claimed defect or fix.
## 2026-10-18 reconciliation and interoperability findings

- Reconciled the Owncast smoke-harness ownership question: the working-tree and canonical BE copies are byte-identical (SHA-256 `8CD4CE7978F92E061ADA314E14941A9556747C1116EC39A311863A1E01505382`). No copy or allowlist change is warranted. The harness has not been rerun in this pass, so this is source-sync evidence only, not qualification.
- Keep this canonical BE continuation ledger as the single 52-lane audit record. The current census remains 52 behavior lanes, 53 source-census entries, and 52 resolved source heads; FediGroups source mapping is still unverified. The old 1,412-row ledger is absent and the earlier 17/52 screen is withdrawn; do not replay or count either as current progress.
- Fedify `756933d07ed00530bfadf73e176563dcdeb4a7ed` was compared with the local forwarded-activity trust path. The signature-retry worker authenticates the HTTP signature and host, then calls `ForwardedActivityVerifier.verify_and_fetch`; only the canonical origin document returned by that verifier is passed to `Federator.perform`. The upstream immutable JSON-LD queue snapshot and context-replay fallback do not map to a demonstrated local TOCTOU defect, so no port is proposed.
- NeoDB `a945c3fa09b6a69e20daceb345d2de36700987b0` adds signed remote identity refresh. Local actor hydration already uses the bounded, public-only ActivityPub document fetcher, supports configured signed requests, and has a relay-signer retry restricted to confirmed signature-authentication failures. This is equivalent capability, not a demonstrated missing implementation; no code change is proposed. The malformed podcast cursor fix is not an equivalent local surface.
- No runtime behavior changed in this reconciliation. Backend/frontend changelogs and deployment state therefore remain untouched; no tests, smoke lanes, or deployments are claimed.

## 2026-10-18 focused matrix follow-up

This pass continued against the canonical BE source and current upstream branches; it did not alter runtime behavior.

- Mobilizon: reviewed main-branch commits through `f2590486f6ee056f01fa05412a16f9a08c65357e`. The remote-media timeout/retry change (`b00757c22341e829270de39673cc4df52e7b1c20`) is isolated to its dedicated downloader and increases retry duration; no direct port is justified without matching failure evidence. Actor-image fixture cleanup and `todos_url` migration compatibility are not analogous local defects.
- snac2: reviewed `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` (self-quote text convention) and `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` (numeric poll-choice parsing). The poll concern is already addressed by Unfathomably's strict choice normalization and bounds checks; the self-quote convention is UI-specific, not a protocol gap.
- Wanderer: revisited attachment-array interoperability (`0f29311ce049079284965f72432aaf3b25ff08b7`). Incoming singleton attachment maps are already normalized to arrays in the BE. Outgoing activity construction retains list values for JSON serialization; no behavioral patch is indicated. The Wanderer internal proxy-secret boundary is specific to its split web/database architecture.
- Streams: checked both branches. `release` remains at `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e` (2026-08-14); `dev` is at `d7cf0472b7fef9052600d6f20ed8822c2dc51735` (2026-08-23). The latest object-array change only adds explicit braces around existing PHP conditionals, so it has no transferable behavior change.
- Takahē: current upstream history remains dormant since 2024-08; no new commit to integrate.
- Flohmarkt: latest commits reviewed through `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (2026-09-10) concern UI tag-cloud/update handling and an undefined variable, not ActivityPub semantics; no analogous source change identified.
- Forgejo: sampled current `forgejo` branch head `0475ce4868b9110dd69c7e4a4f24d37ff5fd1e10` and adjacent commits; reviewed changes are UI toast migration, mirror behavior, dependency bumps, and package metadata. This remains an experimental monitored lane, with no federation-specific port identified in this sample.

No code or deployment change was made in this pass. The remaining outbound singleton-attachment coverage question is a test-coverage opportunity, not an observed wire-format defect; the current behavior is already list-based.

## 2026-10-18 Mastodon quote-card follow-up

- Reviewed Mastodon commits `2517dd0f6a17e7af2e4877003c9c75844f23201a` and `4b4594923341d3f0209ecf21fbb198513ec5c008`. Their nested-card navigation and click-area changes do not require a runtime port: the canonical FE already stops quoted-status click propagation, routes ordinary clicks to the quoted status, and opens middle-clicks in a protected new tab.
- The FE lacked coverage for ordinary quote clicks and parent-card isolation. Added that regression case and replaced the unsupported `fireEvent.auxClick` test helper with a native bubbling `auxclick` event. Focused Vitest result: 1 file, 6 tests passed. The existing FE changelog entry was refined to include both click paths.
- Attempted the focused GoToSocial-inspired backend search-parser test. It did not reach assertions: the Windows environment cannot compile the existing `:majic` dependency because `arpa/inet.h` is unavailable. No backend behavior conclusion is drawn from that attempt; do not install a toolchain or rerun a broad compile to force it.
- Runtime BE/FE behavior was not changed in this batch, so no deployment was needed. The workspace and canonical `unfathomably-wide-federation-smoke.sh` files remain divergent; the current canonical BE file is preserved as authoritative pending a content-level merge, rather than copying either complete file over the other.

## 2026-10-18 BookWyrm and source-state follow-up

- Reviewed BookWyrm PR #4222 (`last_edited_by`) and PR #4215 (dedicated deduplication queue with per-item merge tasks). `last_edited_by` is catalog-edit provenance in BookWyrm's local forms and is not a shared ActivityPub contract; no identity field was added locally. Unfathomably's duplicate remote-fetch janitor already uses a bounded SQL `LIMIT`, preserves executing jobs, and runs within the dedicated cleanup worker, so adding a second deduplication queue would be redundant absent observed queue starvation.
- Rechecked current source heads: Diaspora remains at `f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5` (2026-07-28, Zeitwerk merge); Akkoma remains at `a69f0b9e328dd6c12bf4a308892041035408d03a` (2026-10-05, release packaging). The attempted official GitLab Pleroma API endpoint returned 404; retain the already-recorded official head check rather than substitute an unverified mirror. The Funkwhale API response was empty/unusable, so no source-head claim is added for it.
- Reconciled current artifact identity without overwriting: the BE and workspace Owncast smoke harnesses and browser-workflow harnesses are byte-identical. The wide federation smoke scripts are not (BE SHA-256 `ECB4DC51D5A2399B2147FF84811360CB519503F07661D674D8C4F894146F49E8`; workspace SHA-256 `24828858BFB49C37223C3FD51DC331360B6D59A3C0A37BDBA4955172BCCF3938`). The current machine-readable qualification inventory is a test-case inventory, not a platform allowlist. No broad copy was made; the remaining exact wide-script delta needs selective reconciliation before claiming workspace parity.
- The saved denominator remains 52 behavior lanes and 53 source-census entries, with 52 source heads resolved; the FediGroups hosted-service source mapping remains unverified. This count does not mean all commits are patch-reviewed.

## 2026-10-18 Akkoma rel=me follow-up candidate

- Patch-reviewed Akkoma `478a2057cd2029efa840b1ff7b2e0be9f5c8a820` (verified profile fields). It broadens backlink verification targets to the ActivityPub actor ID, actor display URI, and legacy frontend URL; locally emitted verified field links also carry `rel="me"`, and Mastodon account responses include explicit `verified_at: null` for unverified fields.
- The existing backend changelog records profile-field HTML participating in rel=me parsing, but that does not prove the backlink target set matches this patch. No code was changed without confirming the current source and tests. Keep this as an open high-value profile interoperability comparison, not a completed port.

## 2026-10-18 rel=me implementation and Owncast reconciliation

- The Akkoma `verified_badges_retake` comparison found that current BE field verification included actor ID, actor URI, and the modern `Endpoint.url()/@nickname` profile route, but omitted the legacy `Endpoint.url()/nickname` route. Added the legacy URL as an exact additional backlink candidate, with a separate mocked page linking only to that URL and a regression assertion that it verifies. The existing actor/profile candidates and protocol validation remain unchanged.
- The BE regression test is not qualified locally: `mix test` cannot compile the existing `:majic` C dependency on this Windows host (`arpa/inet.h` is unavailable), and WSL is not installed. The failure occurred before BE assertions; no toolchain was installed. Run the focused test on an existing Linux qualification host before deployment.
- Resolved the Owncast allowlist question from current artifacts: the BE and workspace Owncast smoke and workflow-browser copies have matching SHA-256 values, and both wide-runner adapters accept `owncast`. The distinct wide-runner divergence is scope: canonical BE includes `activityrelay` and `smithereen` in its default local lane set and adapter map, while the legacy Pleroma workspace copy omits those lanes. Keep canonical BE as authoritative; do not replace its broader matrix with the legacy copy.

## 2026-10-18 reconciliation follow-up
- Canonical BE remains authoritative. Owncast smoke/browser copies match; only the legacy workspace-wide runner lacks the canonical `activityrelay` and `smithereen` lanes. No allowlist change is warranted.
- FediGroups is recorded as a hosted service-behavior lane. Its public help documents mention-triggered redistribution of public posts; the implementation repository is not verified, and the host's Mastodon label is directory-reported, not direct NodeInfo evidence.
- The focused BE format check for `lib/pleroma/user.ex`, `test/pleroma/user_test.exs`, and `test/support/http_request_mock.ex` exited 0. Mix emitted local-dev/tag metadata advisories. The focused BE test remains blocked before assertions by the Windows `:majic` dependency's missing POSIX `arpa/inet.h`; do not deploy this unqualified BE change.
- The FE quoted-status regression test passed 6/6 in the prior continuation. Canonical BE/FE changes remain local; no live deployment was performed in this pass.

- Misskey PR #17941 (merged 2026-09-29) was patch-reviewed. BE's inbox and object-fetch signers already include URI queries and preserve an empty trailing `?`; added the missing publisher regression test for `post /inbox?`. No signer implementation change was needed. The focused publisher test has not run because this Windows host cannot compile `:majic` without POSIX headers.

## Bonfire patch provenance correction (2026-10-19)

- `c1d699410eb2` is in `bonfire-networks/activity_pub`, not `bonfire_federate_activitypub`. Its verified behavior handles `Undo{Delete}` for a restored actor by fetching the actor from its origin, restoring the adapter's mirrored actor, then refreshing actor data. See https://github.com/bonfire-networks/activity_pub/commit/c1d699410eb2.
- The safe Unfathomably adaptation remains pending: only consider a stored, actor-matched Undo of Delete for an inactive remote actor, then queue an origin refresh; do not reactivate an account from the Undo envelope itself.
- Bonfire's directed Follow/Undo(Follow) fanout change (https://github.com/bonfire-networks/activity_pub/commit/89075386b7e6) needs no behavioral port: Pleroma's publisher includes external followers only when the actor's follower collection is an addressed recipient, while the followed account is delivered as a direct recipient.
- The Bonfire Create/Announce race finding remains covered by the existing incoming transaction advisory lock. No FE or live-server change was made in this audit batch.

## Bonfire Undo(Delete) actor refresh implementation (2026-10-19)

- Implemented in both the working Pleroma tree and canonical BE. The specialized handler only routes an Undo when its stored Delete is actor-matched, targets that same actor, and resolves to an inactive remote account. It enqueues the existing unique actor-refresh job; it does not change local activation state from the Undo payload.
- Added regression tests for the valid restore signal, an ordinary post Delete, and an already-active actor. Both changed BE trees formatted successfully.
- Runtime qualification is blocked by local toolchain state, not an application assertion: the working tree has Hex lock mismatches for mox/quic/tesla; canonical BE cannot compile vendored majic because the Windows/MSYS compiler command does not resolve Erlang ei.h from the spaced Erlang installation path. No deps were fetched, no lockfiles changed, and the temporary U: SUBST mapping was removed. Do not deploy this unqualified change.

## 2026-10-19 continuation

- Batch 38 reviewed Bonfire `activity_pub` commit `c1d699410eb23c47d450ac3e70488184571ef7ed`. Local code already queues a guarded actor refresh for `Undo(Delete)`, but successful reactivation is not proven and unconditional activation could override local moderation. Disposition and required provenance/test boundary: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH38.md`.
- Owncast reconciliation is closed: upstream v0.2.5 is a real historical release and v0.3.0 is the newer canonical matrix target. The `0.25` shorthand is ambiguous historical-version notation, not a separate source copy. The canonical and working smoke scripts are byte-identical and both pin `owncast/owncast:0.3.0`; no copy merge is needed.
- Matrix-wide source-head refresh totals remain unreconciled. Do not report a global numerator or percentage from the conflicting historical subtotals.
### Batch39: WordPress shared-inbox Delete

- Updated UTC: 
2026-10-19 17:55:35 UTC
- Reviewed upstream commit `Automattic/wordpress-activitypub@2872691531ea66e04da17c0de16daf772f970bf7` against canonical BE ingress.
- No runtime defect found: accepted shared-inbox documents use the durable global `incoming_ap_doc` path rather than recipient-only Delete callbacks.
- Added `test/pleroma/web/activity_pub/personal_inbox_identity_test.exs` coverage for verified Public-only Delete handoff without a local recipient.
- Added `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH39.md`.
- Qualification pending; no product runtime/changelog, FE, or production deployment change.
- Matrix census remains 52 behavior lanes / 53 source rows; FediGroups mapping and overall head-refresh counts remain unreconciled.

### Batch40: BookWyrm catalogue editor provenance

- Updated UTC: 
2026-10-19 18:04:22 UTC
- Reviewed BookWyrm merge head `67adbe9d5a98` (PR #4222) and its two source commits; implementation recorded in `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH40.md`.
- Local BE already derived and stored `lastEditedBy` from authenticated authoring, but catalogue discovery omitted it and FE did not display it.
- Added bounded cached-account resolution, inactive/blocked editor suppression, BE discovery/API coverage, FE parsing and profile-link display, and BE/FE changelog entries.
- Qualification pending. No live deployment in this batch.
- Matrix accounting remains 52 behavior lanes and 53 source rows; FediGroups mapping and overall head-refresh count remain unresolved.

### Batch40 qualification update (2026-10-19 18:10:34 UTC)
- FE focused catalogue test passed 24/24; BE formatting passed for the four changed files. BE behavior tests remain unqualified on this Windows host because the native majic dependency needs POSIX headers. No deployment.

### Batch41: Manyfold F3D renderer review (2026-10-19 18:10:34 UTC)
- Reviewed Manyfold PR #6325, merged Oct. 6, final listed source commit 3caffcbafaf822e6f5a23754a71cd81c2151ce3f. Local FE already provides the safe interaction pattern; no F3D/WASM port because upstream relaxes script CSP with unsafe-eval.
- Identified 3MF preview as a real gap, but do not import ThreeMFLoader until the reported vendored fflate ZIP64 hang (CVE-2026-45820) is resolved and malformed archive limits are covered. No runtime code, tests, dependency, or deployment change in this batch.
- Review: docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH41.md. Matrix-wide head counts remain unreconciled; objective remains in progress.

### Batch 42: NeoDB webhook architecture and Owncast closure (2026-10-19)
- Reviewed NeoDB PR #1805, merge `4064e4d93589f796e6aada724f6769543d956dd9`.
- Kept user-managed NeoDB-style webhooks deferred; transferred the after-commit, identifier-only, revalidated delivery pattern to existing administrator account/report hooks using Oban. Added rollback and failure-boundary coverage. Backend formatter pending; focused BE runtime tests remain unqualified because Windows `:majic` native setup fails before assertions. No FE or live deployment change.
- Owncast reconciliation is closed: upstream v0.2.5 is a genuine older release; use `owncast/owncast:0.3.0` for the current matrix lane. The `0.25` shorthand does not name a second version or source copy. The canonical and working harnesses match byte-for-byte.
- Qualification update for Batch 42: focused `mix format` completed with exit 0 using `C:\tools\elixir\bin\mix.bat`. It printed non-fatal no-git-tags and localhost development-mode notices. Focused BE runtime tests remain unrun due the known Windows `:majic` native setup blocker; do not deploy this batch until those tests pass in a supported POSIX environment.

### Batch 43: current Wanderer, Flohmarkt, Takahē, and snac2 heads (2026-10-19)
- Screened the latest 12 Wanderer, 15 Flohmarkt, 15 Takahē, and 15 snac2 commit entries; patch-reviewed 19 named commits. Findings: attachment singleton/array normalization and no-month-cutoff notifications already covered; stale post-update notification state reinforces Batch 42's post-commit object reload; Takahē's Accept/report/announcement fixes already covered; snac2's expired token cleanup, database pagination, and ActivityPub content negotiation have equivalents. File-backed RSS caching/cleanup and C-specific fixes are not directly portable. No code or changelog change and no deployment in this batch.
- Takahē head is 2024-08-28; snac2 head is 2026-10-17 (v2.96 released Oct 13); Wanderer head is 2026-10-17; Flohmarkt head is 2026-09-10.
- Batch 42 BE webhook runtime tests remain unqualified on Windows because `:majic` setup fails before assertions. Overall matrix audit remains in progress; no global completion percentage is asserted.

## Matrix Batch 44: Owncast correction, Hubzilla, Streams, Forgejo

- Corrected the Owncast history: upstream v0.2.5 is a real older release; v0.3.0 is the current matrix target. The 0.25 shorthand is ambiguous historical-version notation, not a separate source copy. The canonical and working Owncast smoke scripts have identical SHA-256 hashes and both pin 0.3.0. Earlier wording that treated v0.2.5 as mistaken/nonexistent is superseded.
- Refreshed Hubzilla, Streams, and Forgejo heads; screened 116 current commit-page entries and patch-reviewed seven selected changes. No portable source defect was proven. Details: docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH44.md.
- Batch43 notification evidence is narrowed: shared pagination was confirmed, absence of a month cutoff was not. Empty EmojiReact validation and length bounds were confirmed.
- No runtime source, changelog, test, build, FE sync, or live deployment change in this batch. Matrix census remains 52 behavior lanes versus 53 source rows; no global percentage reported. Batch42 webhook qualification remains pending on a supported POSIX runner.

## 2026-10-19 reconciliation correction: Bonfire SKOS term

- Supersedes the earlier continuation note that left Bonfire's `narrower` vocabulary integration open. Matrix patch review Batch 55 implemented the `http://www.w3.org/2004/02/skos/core#narrower` JSON-LD term with `@type: @id`; canonical BE source, focused context regression assertion, and `CHANGELOG.md` now contain the change.
- The term enables interoperable encoding only. Local groups still do not store parent/child hierarchy, so the server does not invent or emit `narrower` relationships.
- Owncast remains closed on `owncast/owncast:0.3.0`; v0.2.5 is the historical release, not a competing current source copy.

## FE changelog-only HA rollout - 2026-10-21

- Deployed the canonical FE dist/changelog.txt as one immutable 1,732-byte artifact. SHA-256: 3306AA05B071BBAA84D8D3DE36599F8F306F0CB2E4F2E47ADCA282E3954338D4; ZIP SHA-256: 8ED4C6ED27EE7CE4AB78EF713C564A0FFBA41D1323F54EE2AF6E9A212AA05717.
- Rolled social-b first, then social-a, using the planned-drain helper. The public health route identified social-a while B was drained, then social-b while A was drained. Both direct /changelog.txt reads and the public read returned HTTP 200 with the same new SHA-256. Both nodes returned to ready with connected_nodes=2; public /healthz is alive.
- Scoped 745-byte pre-update copies were retained at /var/backups/unfathomably/uf-fe-changelog-20261021-215009Z-fe-social-b/changelog.txt and /var/backups/unfathomably/uf-fe-changelog-20261021-215009Z-fe-social-a/changelog.txt; both match the prior SHA-256 69118023D754BA5E066DA778DF42E6E3797831B0774295A7871DFD35FC8EF2AA. Private staging directories were removed. No Pleroma restart occurred.
- pleroma.service returned no error-priority journal entries since the deployment start. This was a static changelog overlay; no FE build or BE application deployment was part of this rollout.
- The API/UI owner view remains at 1,207 dispositioned / 205 open-revalidation / 1,412 total. The static-text rollout closes no additional owner. Full artifact and HTTP receipts are in E:\codex-state\uf-fe-changelog-20261021-215009Z\rollout-receipt.json.
## BE changelog text overlay - 2026-10-21

- Synchronized the canonical BE changelog.txt to /opt/pleroma/changelog.txt on social-b, then social-a. The 29,150-byte file SHA-256 is 85D1F4F3BFDDBFC7408B60A78746176427121E74F540D04FDDB7167A77DA57DE. Both live copies match it and retain pleroma:pleroma ownership with mode 0644.
- Before replacement, both nodes had the same 26,359-byte file with SHA-256 307C5863DD3431161321FDECF87C8AB36054F5228DF811EC931754B28FEF5ECC. Scoped rollback copies are retained at /var/backups/unfathomably/uf-be-changelog-20261021-220411Z-be-social-b/changelog.txt and /var/backups/unfathomably/uf-be-changelog-20261021-220411Z-be-social-a/changelog.txt.
- This was a text-only overlay, applied to one node at a time while each remained ready. No BE code was installed and Pleroma was not restarted. Both nodes returned ready with connected_nodes=2; no error-priority pleroma.service journal entries were returned since the update.
- Private staging directories were removed. The immutable artifact and receipts are in E:\codex-state\uf-be-changelog-20261021-220411Z\.
- The API/UI count remains 1,207 dispositioned / 205 open-revalidation / 1,412 total; syncing this changelog did not close an owner. This is separate from the FE static changelog rollout recorded above.
## Native API/UI snapshot drift - 2026-10-21

- The current write target remains docs/UPSTREAM_MATRIX_WINDOW_2026-10-01.csv (1,412 rows, SHA-256 6F29835148341E28C0FDBC7079FFDA596D7D3D4C41786D3CD76AB85520EB8F43).
- The retained 3712 crosswalk is a historical 1,412-row exact repository/full-SHA join (SHA-256 3ED44DECE5093F405CA0A1D70B42C7F1C29A3AB7FBDF00637A9DC0CA7416F2C2). After the exact Bonfire row update, 192 dispositions differ from the current write target; do not copy its disposition column.
- The latest saved ledger-native-api-ui-3727.csv is a 1,412-row snapshot (actual SHA-256 88707D2862497E88E8584002271A540DBCC4719C10511D1BAD337C6E801568B8), with 200 exact repository/SHA disposition differences from the current write target. Its associated native3727-owner-progress.json claims SHA-256 7d9563389d21bcdedd035683202695ed8af8ad84995a6413048a28efa093be8b and 1,217 dispositioned / 195 open; that claimed hash does not match the file currently present. Treat both as historical evidence, not a current status mirror.
- Therefore the 1,207/205 figure recorded above remains a one-row update to the Oct 20 status view. It is not a completed identity reconciliation or a recomputation from these snapshots. Revalidate exact repository/SHA owners against current source and release evidence before changing more rows.