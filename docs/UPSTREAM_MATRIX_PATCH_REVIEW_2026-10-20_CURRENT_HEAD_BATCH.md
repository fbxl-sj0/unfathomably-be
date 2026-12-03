# Upstream matrix patch review: 2026-10-20 current-head batch

This receipt separates changes that were implemented from upstream-only changes
and from audit work that remains open. A no-port disposition applies only to
the exact patch described, not to the full platform or its remaining history.

## Implemented

- Mastodon `ff9c250ca6fa7acdf73330f8824c4f9b35d89582` (2026-10-20): guarded
  status media hotkey access when the current status or its attachment list is
  absent. The existing media/video modal behavior is preserved. Changes are in
  the canonical FE `status.tsx`, `pure-status.tsx`, and its Unreleased changelog.
  Qualification and deployment remain separate.
- Misskey `8802b29c1336a29c39dfcdd98a1045b9bdef36e6` (2026-10-20): added a
  1 MiB maximum inbound frame size to the Mastodon-compatible streaming
  WebSocket endpoint, before control-frame JSON handling. Compression was
  already disabled and existing outbound limits remain unchanged. Changes are
  in the canonical BE endpoint and Unreleased changelog. Qualification and
  deployment remain separate.

## Exact patches reviewed

- Lemmy `714f08ed806202a09559b293ab36489910f3bf8b` (2026-10-20): sets the
  Rust workspace lint `unsafe_code = "forbid"`. This is a Rust compile-time
  policy and has no direct equivalent in the Elixir application source; no
  behavior was ported.
- PeerTube `1e499b13d1ef` (2026-10-16): translation catalog refresh only; no
  product behavior to port.
- BookWyrm `bb3a27268da5` (2026-10-20): Python `aiohttp` dependency update
  only; not a cross-project behavior change.
- BookWyrm `fad15e4bacca` (2026-10-19): prevents suggestion pages from
  dereferencing missing default editions and filters books without editions;
  also guards authenticated-only merge banners and missing-book shelf actions.
  These changes target BookWyrm's Django model/template behavior. No equivalent
  Unfathomably defect was established in this patch review, so it is not marked
  as a port.
- BookWyrm `167fbe0c5814` (2026-10-19): removes per-user ownership from shared
  Series objects and extends ActivityPub Series/SeriesBook handling. The
  canonical BE already supports actorless shared Series and has a regression
  covering that behavior; no additional schema change is indicated.
- Fedify `110e47e406593099013609dc88aeb0d26fe2347a` (2026-10-13): rejects
  array-shaped JSON WebFinger responses as invalid resource descriptors. The
  canonical BE already matches only decoded maps in `webfinger_from_json/1`
  and returns `:invalid_webfinger` for other JSON values; no additional patch
  was needed.
- Fedify `756933d07ed00530bfadf73e176563dcdeb4a7ed` (2026-10-17): reviewed
  actorless FEP-7aa9 authentication and immutable JSON-LD context snapshots.
  The local inbox already derives a missing FeatureRequest actor only from a
  verified direct HTTP signer whose origin matches the request ID; controller
  and inbox-guard tests reject cross-origin and non-owner cases. Local feature
  authorization fetches the collection by its canonical ID and requires one
  `attributedTo` owner. The local integrity-proof verifier uses bounded
  `eddsa-jcs-2022` / `mldsa44-jcs-2024` JCS and does not fetch JSON-LD contexts;
  the signature-retry context preserves parser-verified digest headers, not a
  mutable remote context. No equivalent context-reinterpretation path or
  portable Fedify queue abstraction was found, so no code port was selected
  for these portions. The remaining queue changes are now dispositioned:
  `ReceiverWorker` applies Oban uniqueness across active and retry states using
  operation, stable `activity_key`, and inbox recipient; `Federator` derives
  that key from activity type/ID, embedded Create object type, or a stable hash
  for idless activities. Recipient scope is intentionally retained rather than
  copied from Fedify's queue-level idempotency setting. Fedify's
  oversized-message fallback addresses limits of its pluggable message queue;
  no equivalent Oban/PostgreSQL enqueue failure was established, and processing
  inline would bypass durable retry handling. This commit is now fully
  dispositioned with no additional code port selected.
- Hubzilla `788d6943fc4d787b2d92a82d4f340bfb65c975f9` (2026-10-20): URL-encodes
  `mid`/item-hash query values in Channel and Hq links. The BE web layer has no
  matching `mid=` URL parameter, so this is a platform-specific fix with no
  corresponding local code change.

## Current implementation batch: ML-DSA-44 HTTP signatures

- Added bounded ML-DSA-44 Multikey handling for inbound RFC 9421 signatures.
  The selected key must be explicitly listed in the actor's `assertionMethod`,
  and the signature must use the exact `ml-dsa-44` algorithm label and C2SP
  public-key/signature lengths. Named-key history keeps the typed key material.
- Added focused acceptance, assertion-delegation, algorithm-binding, length,
  and key-history coverage. The test command did not reach ExUnit: Windows `make`
  first lacked `uname`; adding Git's tools exposed the workspace path spaces to
  `erlang.mk`, causing recursive bogus targets. That run was interrupted. This
  change is unqualified and undeployed pending a Linux-compatible test run.

## Remaining-work accounting

These ledgers measure different things and overlap; they must not be summed as
one backlog total:

- Matrix coverage: 52 behavior lanes, comprising 51 source-backed lanes and
  one behavior-only FediGroups lane.
- Current-head acquisition is recorded for all 51/51 source-backed lanes.
  microblog.pub's current SourceHut head is
  `9c8693ea555d6363c8e56798df640489fa6b4f44`; its exact patch disposition is
  unresolved, so this is one patch-review item rather than an acquisition gap.
- Historical commit window, 2026-09-22 through 2026-09-30: 1,412 unique
  repository/SHA rows across 33 streams have dispositions, but patch-review
  receipts are not joined. Eight rows match the partial SHA index; the other
  1,404 are not presumed unreviewed.
- Mastodon 2026-10-13 through 2026-10-20: latest joined baseline is 7 full,
  1 partial, and 95 untouched of 103. Six later SHA-level review records are
  not joined to the window yet; reconcile those before reporting a refreshed
  count.
- Mastodon 2025: the last known queue has 113 open of 119; refresh/reconcile
  before treating this as current.
- API/UI ledger: 206 open candidates remain in the last known snapshot. They
  are stale candidates, not confirmed defects, and overlap other audit work.
- PeerTube: the seven-day substantive slice is 19/19 dispositioned; 13
  translation-only changes are tracked separately.
- Other explicit follow-ups: the implemented FEP-8967 source repair remains
  unverified, and the closed WriteFreely dial-time SSRF comparison has wire
  tests but remains unqualified.

No single remaining-work total is defensible until the current-head receipts,
historical SHA joins, and stale candidate ledgers are reconciled. No tests,
build, lint, or deployment were run for this receipt.

## This-turn progress

Two previously open exact patch reviews are now closed: Fedify
`756933d07ed00530bfadf73e176563dcdeb4a7ed` and Hubzilla
`788d6943fc4d787b2d92a82d4f340bfb65c975f9`. Neither showed a missing local
behavior worth changing. This is patch-review progress, not a matrix-wide
review count. No source code changed; the two current-head implementations
listed above remain unqualified and undeployed.

## Continuation qualification, 2026-10-20

- FE status-keyboard suites: 2 files and 55 tests passed using the installed
  local Vitest binary. They cover surrounding status/keyboard interaction
  paths, but not the exact missing-attachment media-hotkey guard. The FE patch
  remains unqualified pending a direct regression case.
- BE inbound WebSocket frame-size cap: still unqualified; use a supported
  Linux test runner rather than repeating the failed Windows build-tool path.
- SourceHut current head acquisition is complete for microblog.pub. Review its
  exact patch once against the recorded SHA above and close the conflicting
  retry-limit receipts without re-fetching the same head.
- Owncast remains closed and was not revisited.
