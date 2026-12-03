# Upstream matrix source refresh, batch 5

This is a scoped continuation of the 52 behavior-lane matrix. It records exact
source diffs checked on 2026-10-19; it does not claim whole-matrix completion.

## snac2

The official Codeberg commit feed through 2026-10-17 contained three behavior
changes in the 2026-10-12 to 2026-10-19 window:

- `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` recognizes the author's `RE: URL`
  composer marker and emits quote fields only when the referenced object is
  authored by that same account. No port selected: Unfathomably uses structured
  quote references and supports quoting other authors; the marker convention is
  not a wire protocol requirement.
- `49c0e102337bf18c79c152ad20902586ab4005b9` corrects `fseek` argument order
  in snac2's local file-backed index reader. No comparable C file-index code or
  behavior exists in this BE.
- `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` reads a poll choice index with
  snac2's numeric-value helper instead of `atoi`. Unfathomably's Mastodon vote
  controller receives schema-cast integer choices and the poll domain layer
  validates option bounds and single/multiple-choice rules; no matching defect
  was established.

The other four commits in that date window update release notes or the version.
They were screened as non-behavioral, not counted as patch reviews.

## Funkwhale

- `cf59a66aec5071d6fbc7a2fd379792f84e3b8b62` validates OAuth application
  scopes against the creating user's permissions and deletes existing
  non-superuser applications with privileged `instance` or `reports` scopes.
- Unfathomably's Pleroma-compatible public app registration can create
  unbound client credentials, so the creator-owned application validation and
  data-deleting migration are not directly portable. Its authorization path
  already limits scope grants to registered app scopes and restricts admin
  scopes to eligible staff. The reviewed source did not establish a bypass of
  those checks. No destructive migration or incompatible public-client scope
  restriction was added.
- Separately, the canonical BE received malformed-scope input hardening in the
  preceding batch. That is local robustness work, not a claim that it is a
  direct port of this Funkwhale authorization fix. Its focused test remains
  unqualified because the available Windows Mix invocation failed before test
  execution in the dependency make step.

## Reconciliation evidence

- The current Owncast smoke script, Owncast browser workflow, and wide
  federation runner have identical SHA-256 hashes in the workspace BE mirror
  and canonical `unfathomably-be`. The earlier allowlist discrepancy is not
  present in these current artifacts; no copy or overwrite was needed.
- Takahē's official repository API reports its last commit as
  `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` from 2024-08-28. Diaspora's
  latest checked head remains `f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5`
  from 2026-07-28. These are head checks, not newly counted patch reviews.
- This batch adds four patch-level reviews. The raw census has 53 rows, but
  the commit-audit denominator is 52 mapped source repositories; the extra
  FediGroups row is a rejected attribution candidate, not a commit source.
  FediGroups remains a behavior-only hosted lane unless its operator confirms
  a public implementation repository. The matrix-wide patch-review numerator
  remains unreported until the per-repository commit ledger is reconciled.
- No FE source changed and no production deployment was made. The protected
  migration handoff remains outstanding; guardian, supervisor, and timeout
  controls were not touched.

## Next

Continue the unresolved source diffs without repeating these commit SHAs,
reconcile FediGroups as a hosted behavior lane, and qualify pending BE changes
on a Linux-capable runner before any production release.

## Additional patch review, 2026-10-19

- PeerTube `327f6697305026cd7afacb3e50075f2074fa46f8` (2026-10-15) preserves external channel-import order when a failed video import is retried. It propagates import origin through retry jobs and keeps the external publication timestamp when publishing the imported video. This is PeerTube's internal YouTube/channel-import pipeline, not ActivityPub federation behavior or a workflow Unfathomably performs; no direct port was selected. The commit adds regression coverage for retry ordering.
- FediGroups is retained as a behavior-only hosted lane. The 53rd raw census row is a rejected source-attribution candidate; it is not assigned to the hosted service. See the official [home](https://about.fedigroups.social/) and [help](https://about.fedigroups.social/help).
- This is an audit-only update. No product code, changelog, FE, or live node changed; no tests were needed for the documentation disposition.
## Owncast reconciliation and Ghost ActivityPub source screen

Owncast is now one unambiguous matrix source: the canonical repository is
[owncast/owncast](https://github.com/owncast/owncast), version 0.3.0. The prior
"0.25" reference was a mistaken reading of 0.2.5, not a second implementation
or a reason to preserve a duplicate source row. Keep the existing single
Owncast behavior lane mapped to the canonical repository and close this
reconciliation question.

For [TryGhost/ActivityPub](https://github.com/TryGhost/ActivityPub), the
main-branch history was screened across the full seven-day window from Oct 12
through Oct 19, 2026. The two current GitHub history pages contain 35 commits
in that window. Patch headers and changed-file lists show only package manifests
and lockfiles, CI action/version digests, and Docker image/base-image tags.
The inspected `sanitize-html` update changes only the package version and lock
entry. No ActivityPub handler, wire-format, delivery, or user-workflow change
was found to port to Unfathomably; no BE/FE source or release changelog change
was made from this screen. Older Oct 9 and Oct 5 entries encountered during
pagination were excluded from the seven-day count.
## BookWyrm main-branch review (2026-10-12 through 2026-10-19)

The current main history was screened across both GitHub history pages (20
recent Atom entries plus the in-window entries on the next page). The latest
main-history entry is `167fbe0c5814dbfd64ebba8c236ddaa6bb32a931`, merged Oct 19.
Some pull-request commits retain their original author dates, so merge dates
and patch dates were kept distinct.

Patch review focused on the merged book/workflow and maintenance changes:

- [#4137](https://github.com/bookwyrm-social/bookwyrm/pull/4137) removes a
  phantom default user/actor from Series; BookWyrm SeriesBook membership still
  carries the user attribution. Unfathomably already accepts `Series` and
  `SeriesBook` as BookWyrm object types and does not model a Series as an
  account, so no code change is needed.
- [#4214](https://github.com/bookwyrm-social/bookwyrm/pull/4214) filters
  suggestions whose Work has no editions and guards missing default editions.
  That invariant belongs to BookWyrm's Work/Edition schema; Unfathomably stores
  remote catalogue references and shelf memberships by ActivityPub URI, so a
  direct port would impose the wrong model.
- [#4215](https://github.com/bookwyrm-social/bookwyrm/pull/4215) and
  [#4221](https://github.com/bookwyrm-social/bookwyrm/pull/4221) move large
  duplicate-merge work into per-item tasks and skip duplicate scans when only
  an edition's display rank changes. The latter trigger does not exist in our
  book URI/shelf model; our existing remote-fetch job uniqueness and bounded
  janitor work are the closest applicable protections.
- [#4222](https://github.com/bookwyrm-social/bookwyrm/pull/4222) records the
  editor for catalogue changes. This is useful collaborative-catalogue
  provenance but does not alter ActivityPub delivery; it remains a separate
  product enhancement rather than a safe protocol patch.
- [#4224](https://github.com/bookwyrm-social/bookwyrm/pull/4224) returns an
  exact account-handle result before fuzzy search. It addresses BookWyrm's
  trigram query returning an entire remote instance; no equivalent failure was
  established in Unfathomably's existing remote-account resolution path.
- [#4226](https://github.com/bookwyrm-social/bookwyrm/pull/4226) uses the
  canonical `viaf` field instead of the legacy `viafId` mapping. Our reading
  discovery already converts `viaf` identifiers to VIAF links.
- [#4227](https://github.com/bookwyrm-social/bookwyrm/pull/4227) separates
  rating-only items from written reviews in feed filters. Our protocol catalog
  already distinguishes BookWyrm `Rating` from `Review`, and native status
  context renders the rating separately; no serializer change is needed.

The in-window remaining commits are presentation labels/layout, catalogue
identifier form fields (BnF and LibraryThing), CI action updates, and tests for
the per-item merge task. No additional BE/FE source change was justified by
this review; therefore no application changelog entry or deployment was made.
## Mobilizon / Kaihuri source-head review (2026-10-19)

The maintained source is [Kaihuri's Mobilizon repository](https://framagit.org/kaihuri/mobilizon), not the archived Framasoft mirror. Its current main Atom feed contains 40 entries and ends at `f2590486f6ee056f01fa05412a16f9a08c65357e` on Sep 30, 2026; no later main commit was exposed. The source head and the recent federation/event/security patches were screened.

- `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4` reverses removal of the `actors.todos_url` database column while dropping todo tables. Even a feature being retired can leave an actor property required by peer interoperability. Unfathomably has no Todo collection endpoint to advertise, so the field itself is not portable; retain this as a warning against removing advertised actor links without checking peer expectations.
- `d2688d53012af4938f4b8f73734729b6918c2d9d` preserves event media when an update omits `picture`, and resolves media UUIDs through an actor-scoped helper. Our ActivityPub Event validator normalizes top-level Image objects into the shared attachment model rather than using Mobilizon's GraphQL media-UUID mutation, so this patch has no direct API counterpart to port.
- `b00757c22341e829270de39673cc4df52e7b1c20` changes remote media download timeout behavior. Unfathomably already has per-request RichMedia timeout controls, so no blanket timeout change was selected.
- `25a9304d99ae2904ad82fe0b309f876d53117b11` moves theme initialization out of an inline script to satisfy CSP. This is a useful CSP-preserving implementation pattern, not a direct patch to our distinct Soapbox frontend boot path.
- The remaining reviewed recent entries are release/dependency housekeeping, a timezone-data regression investigation, test isolation, Oban migration maintenance, event cache headers, and event-picture update behavior. No proven code defect or safe direct port was found in this source slice; no application code or release changelog changed.

## WordPress ActivityPub current-main review (2026-10-12 through 2026-10-19)

The public GitHub commits API reports current `trunk` head
`aa65a64a683a4b97899fdf110d9d92d7ab16f099`. Filtering commit history by
committer timestamp in the stated UTC window yields 28 commits. This corrects
the earlier provisional count of 35, which came from paginating feed entries
and was not a reliable distinct commit count.

The ten behavior-bearing commits in the window were reviewed:

- `aa65a64a683a4b97899fdf110d9d92d7ab16f099` skips unusable remote media
  attachments. The BE's `prepare_attachments/1` drops malformed/non-HTTP
  attachment URLs, while incoming Note/Page validation bounds structured media
  and keeps overflow URLs as escaped links. No corresponding defect was found.
- `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1` generates WordPress summaries
  from filtered block content and honors its `<!--more-->` marker, including
  Details blocks. Unfathomably does not generate WordPress block excerpts for
  remote posts, so this behavior has no direct port.
- `6e1a605267cfd108d68dc2f8714668386dd3f234` anchors WordPress rewrite rules;
  Phoenix route matching has no equivalent rewrite-rule boundary.
- `b9ba47b1b02981ab885d4e9994ae502637523cbe` and
  `cbe134209a483c3b78f6ea64cbd057fe50931cc9` restrict FeatureRequest and
  QuoteRequest approval to the owning collection/post. The BE already binds
  FeatureRequest approval to its local target actor and validates QuoteRequest
  quote ownership plus approval authority over the quoted post. Existing
  request-validation tests cover mismatched owners; no authorization gap was
  established.
- `901b67e0444f260333205d8e916f2d4941082536` strips path/query/fragment data
  from WordPress handle-host parsing. The BE's WebFinger resource parser
  requires an exact configured host, and its domain regression test rejects
  path, query, fragment, and extra-`@` suffixes.
- `1092ffbf5538d8aa3ac76a7dcadc1b406ad08b76` adds internationalized WebFinger
  handles. The BE already emits IDNA A-labels and resolves Unicode and punycode
  local domains, with regression coverage. The WordPress UTS#46 implementation
  is not a direct dependency-compatible port; no host-authorization mismatch
  was established in the existing BE flow.
- `0b90c5af999538b3d799477ffa008caaab7a14c9` removes a WordPress shortcode
  filter toggle; no corresponding setting exists in the BE.
- `a2cbe62fdac64fbfd32ce56146a0898bc40dc823` corrects local counts in the
  WordPress Mastodon-app integration; the BE does not implement that plugin
  integration.
- `3e0c07e5a096ca8b5c054423e6143a503f8a51bd` renders WordPress ActivityPub
  objects for logged-out visitors; that concerns its local WordPress display
  integration, not the BE's incoming-object normalization or visibility rules.

The other 18 commits are dependency/tooling updates or a test-only change.
No direct code change was selected, and no BE/FE release changelog or live
deployment change was made from this source review.

## Manyfold (main, 2026-10-12 through 2026-10-19)

- Reviewed 107 unique commits by committer UTC date in the requested window.
  The current `main` head observed was `9a747df047d3013eb079f125d1f64e7171adbe45`.
- Reviewed the behavior-bearing changes in Manyfold PRs #7356, #7349, #7347,
  #7348, #7343, and #7325. Other changes in the window were predominantly
  dependencies, CI/devcontainer maintenance, localization, or test work.
- PR #7356 renders Markdown and plain-text files directly instead of placing
  them in an iframe. This is a useful Worlds workflow pattern, but it does not
  map to the current model-resource API, which exposes a single model file
  rather than a typed file collection. A future implementation needs an
  explicit, bounded resource contract and safe Markdown rendering; it must not
  fetch arbitrary remote file URLs from the browser or render raw HTML.
- PR #7349 adds editing of locally owned text files. It does not authorize
  editing remote ActivityPub resources, so no remote write behavior is copied.
- PR #7343 fixes Manyfold's F3D renderer autoloading, grid options, color range,
  and user-preference background. Unfathomably's viewer supports different
  model formats and is not using this F3D renderer, so this is not a direct
  patch candidate.
- PRs #7347 and #7348 improve ActivityPub alternate-link discovery and MIME
  handling. The BE already has bounded alternate-link discovery and emits
  ActivityPub alternate metadata; no missing behavior was found in this pass.
- PR #7325 adjusts PDF iframe sandboxing for Manyfold's own PDF viewer. The FE
  does not embed arbitrary remote PDFs, and its existing embedded-content path
  remains sandboxed, so no sandbox relaxation is appropriate.
- Disposition: no runtime source change. No BE/FE release changelog or live
  deployment change was made from this review.

## Owncast source reconciliation (closed)

- The canonical source remains `owncast/owncast`, with v0.3.0 as the current
  release lane and v0.2.5 as its historical predecessor. The alleged "0.25"
  reference was a mistaken reading of v0.2.5, not a second source copy. The
  official release history confirms both tags in this single repository.
  Keep one lane and do not reopen the reconciliation absent new evidence.

## Bonfire current-source window (2026-10-12 through 2026-10-19)

- Reviewed the 38-commit `bonfire-networks/bonfire-app` window through `b76a51b8fbc8003eebb2ed0f68c057ad08ec0597` and the ActivityPub extension work pulled in during this window. The `groups` and `perf` app commits initially flagged by their subjects are translation-only; the executable changes are primarily coordination/ValueFlows flavor configuration, release workflows, and dependency pins.
- Bonfire's FEP-9b2b work is a real interoperability feature, not merely terminology: Topic actors identify their topic scheme and parent, parent Groups expose child Topics, topic participation inherits the parent group's members, and a topic is followed rather than joined. Unfathomably has no persisted parent/topic relation, so emitting SKOS aliases or `broader`/`narrower` without implementing that model would advertise relationships the server cannot maintain. This is retained as a full-stack feature candidate, not marked implemented.
- Bonfire's dead-host probe/backoff settings were compared with the existing Unfathomably reachability path. The BE already persists bounded per-host backoff, deduplicates/race-protects probes, and schedules recovery probes; copying Bonfire's numeric settings would duplicate policy without evidence of a local failure.
- Bonfire's 42-second container stop grace is deployment configuration, not an ActivityPub behavior. The application supervisor does not establish that value as a source-level requirement, so it was not transplanted.
- Disposition: no source patch is justified by this window without implementing the separate end-to-end topic hierarchy. Bonfire source-head audit progress is 30/52; 22 source-head windows remain.

## NeoDB current-source window (2026-10-12 through 2026-10-19)

- Audited the five commits in `neodb-social/neodb` by committer time through head `5a6fd10bd628707299cfefbab74d55f4c6faaadd`. This includes a Weblate commit whose author date is Oct. 7 but whose committer date is Oct. 15; the date-window count uses committer time consistently.
- `Fix signed actor refresh during account migration` changes NeoDB's migration-alias actor refresh to use its signed GET helper. Unfathomably's `User.fetch_by_ap_id` path goes through the bounded, origin-validated ActivityPub document fetcher; signed object fetches are enabled in the BE defaults, and relay retry is limited to confirmed signature-authentication failures. No behavior patch was needed.
- `Ignore a malformed ?last= cursor on the podcast episode list` makes an invalid timestamp act like no cursor. The corresponding Unfathomably NeoDB discovery path only surfaces a `last` reference after bounded HTTP(S) URL parsing, while our API timeline cursors use typed validation and integer-ID casts. No matching defect was established, so no speculative cross-endpoint change was made.
- The `ty` type-checker changes, Ruff/djLint updates, dependency lock refresh, and Portuguese (Brazil) translation are ecosystem-local maintenance; they do not map to BE/FE runtime code or dependencies.
- Disposition: no source patch justified by this window. NeoDB source-head audit progress is 31/52; 21 source-head windows remain.

## Flohmarkt current-source window (2026-10-12 through 2026-10-19)

- Verified the canonical Codeberg repository `flohmarkt/flohmarkt`, default branch `master`, at head `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (committer time 2026-09-10T19:11:46+02:00).
- The bounded 40-commit fetch confirms no commits by committer time in the Oct. 12-19 review window. No code or dependency change is applicable for this interval.
- Disposition: empty current-source window, no patch. Matrix source-head progress is 32/52; 20 source-head windows remain.
### Wanderer, 2026-10-12 through 2026-10-19

- Reviewed the 17-commit committer-date window through `298d3369354862d96bd1f769880a047ca90e2b2e` in `open-wanderer/wanderer` (`dev`).
- Confirmed singleton-or-array ActivityPub attachment normalization already exists in Unfathomably. Wanderer's bounded plugin lookup and serialized Nominatim rate limiting have no directly equivalent feature gap in this backend.
- Applied the actionable GPX lesson: GPX `trkseg` and `rte` boundaries are now retained in route previews. Backend responses expose `paths` while preserving legacy `path`/`point_count`; the frontend validates multiple paths, accepts older single-path responses, and draws each line independently.
- Added focused BE and FE regression coverage and recorded this source-head window as reviewed.