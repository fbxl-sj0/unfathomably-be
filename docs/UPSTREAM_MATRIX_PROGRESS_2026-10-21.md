# Federation Matrix Review Progress, 2026-10-21

This is a dated progress receipt, not a claim that the matrix audit is complete.

## Reconciliation update, 2026-10-22

- The canonical `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv` was observed at
  1,563,435 bytes with 1,414 data rows and the ten-column audit schema at
  2026-10-22 02:19 UTC. This is two rows more than the 1,412 rows covered by
  the prior progress receipt. The exact two-row SHA-to-review-receipt join is
  still outstanding; do not classify those rows as open or closed, or reduce
  any other queue, until their identities are matched.
- PeerTube commit
  [`1b99282aedd4ccf97c81b2967ba36a381ac8b5dd`](https://github.com/Chocobozzz/PeerTube/commit/1b99282aedd4ccf97c81b2967ba36a381ac8b5dd)
  caps recursive thread loading. The local BE already exposes bounded,
  cursor-paginated ancestor/descendant endpoints; the FE previously enabled
  that path only for Truth Social. The FE now enables it for the Unfathomably
  backend family, with regression coverage proving stock Pleroma remains on
  its compatible path. Focused Vitest result: 36 tests passed.
- PeerTube commit
  [`af0c8a47da7dd235cc5add6e2331525ad90d532e`](https://github.com/Chocobozzz/PeerTube/commit/af0c8a47da7dd235cc5add6e2331525ad90d532e)
  prevents users from reporting videos they own or collaborate on. Our report
  API has no video-channel collaborator ownership model, so transplanting this
  check would invent policy rather than close an equivalent gap. Reviewed;
  no BE behavior change is warranted from this commit.
- The 52-lane inventory, 26 current-ref predecessor reconciliations, the
  Mastodon candidate queues, and the separate 206-candidate Native API/UI
  queue remain unchanged and overlapping. The Native API/UI ledger is
  `authoritativeledger-native-api-ui-3388.csv`.
- Refreshed the current snac2 `master` head to
  `b987757ecfdba0346a4f3b80c6f19175ead8d916` (parent
  `7c36898eb20484149627fd31bd8b05aebad342d9`). Its exact patch removes the
  `video/mp4` Link attachment special case that had just been added for
  PeerTube. The local BE handles video attachments through its own
  ActivityPub normalization path; dropping MP4 links globally could hide valid
  PeerTube media, so no source change is justified without a protocol fixture.
  The previous matrix head was `0c4f33b24c41fe38a5fb8ace5f72faac36577590`;
  the intervening range is still unjoined, so the 26-ref queue is unchanged.
- Refreshed Streams `dev` and `release`; both remain at their already-reviewed
  SHAs. The existing review correctly rejects selecting only the first object
  from an ActivityStreams array because that silently drops the rest. The head
  crosswalk summary was corrected to match the actual patch.
- Iceshrimp JS and Iceshrimp.NET branch APIs still expose their current SHAs,
  but commit and patch URLs return a Forgejo sign-in page. No exact diff or
  source disposition is claimed for those heads.

## Remaining work, measured as separate overlapping queues

- Behavior matrix: 52 lanes. The latest ref refresh covered 53 branch refs
  across 52 inventory projects; all 53 resolved. Five of the 31 refs without
  exact predecessor-head receipts now have patch dispositions, leaving 26 to
  reconcile. This is a patch-receipt queue, not a due-head refresh count.
- Historical commit window: 1,412 repository/SHA rows have recorded
  dispositions, but there is no complete SHA-to-patch-review receipt join.
  Of these, 1,404 are absent from the 218-SHA reference index; absence is not
  evidence of an unreviewed commit.
- Mastodon 2026: 103 candidate SHAs, with conflicting 7/103 and 14/103 receipts
  and six later SHAs still to reconcile.
- Mastodon 2025: 113 of 119 candidates were open in the last snapshot.
- Native API/UI audit: 206 candidates were open in the last snapshot.

These queues overlap. Do not sum them into a single remaining-work number.

## Fedify inbox security and compatibility review

Reviewed the official Fedify 2.5.0 changelog items around actorless activities,
authentication evidence, and stable inbox interpretation, plus the Fedify
2.3.10 `routeActivity()` correction (short commit `9f0bf31`).

- Actorless FEP-7aa9 `FeatureRequest` is already supported narrowly. The inbox
  guard derives the actor only from an active, verified direct signer and only
  when the activity ID shares that signer's web origin. The plug tests cover
  the accepted case and cross-origin rejection.
- The forwarded-activity path already uses the origin's canonical fetched
  document for processing. Its verifier returns the fetched document, and its
  tests reject relay-supplied changes to content and audience.
- Normal inbox delivery queues the parsed request parameters and processes
  that same map. The inspected path has no equivalent of `routeActivity()`
  verifying a separately fetched activity and then queueing the caller's
  unverified copy.
- The context-snapshot trace found no equivalent vulnerability in the reviewed
  inbox path. `DataIntegrityProof` verifies the raw JSON representation using
  JCS and does not fetch or expand remote JSON-LD contexts. Legacy
  `RsaSignature2017` input is only a bounded forwarding marker; authorization
  and processing use the fetched canonical origin document. The delayed inbox
  path queues that same decoded document rather than reparsing a relay body.
- Added regression coverage proving relay-supplied top-level and embedded
  `@context` values are not retained when the canonical origin document is
  returned. No runtime source change was warranted. This closes only the
  context-snapshot question for these handlers, not the full Fedify lane or
  the remaining 26 predecessor-patch reconciliations.

## Next work, in order

1. Reconcile the 26 current refs that still lack exact predecessor-patch
   dispositions, without treating the missing baseline as an unreviewed patch.
2. Join the Mastodon 2026 receipts to exact SHAs and resolve the 7/103 versus
   14/103 discrepancy.
3. Continue the separate Mastodon 2025 and Native API/UI queues, recording
   exact SHAs and dispositions rather than inferred completion counts.
4. Reconcile the historical commit rows against exact patch-review receipts;
   keep missing reference-index entries unclassified until evidence exists.

## Evidence inspected

- `lib/pleroma/web/plugs/inbox_guard_plug.ex:57-82`
- `test/pleroma/web/plugs/inbox_guard_plug_test.exs:88-164`
- `lib/pleroma/web/federator.ex:101-127`
- `lib/pleroma/workers/receiver_worker.ex:118-135`
- `lib/pleroma/web/activity_pub/forwarded_activity_verifier.ex`
- `test/pleroma/web/activity_pub/forwarded_activity_verifier_test.exs`
- `lib/pleroma/web/activity_pub/data_integrity_proof.ex`
- `test/pleroma/web/activity_pub/data_integrity_proof_test.exs`
- [Fedify changelog](https://unstable.fedify.dev/changelog)
- [Fedify releases](https://github.com/fedify-dev/fedify/releases)

## Mastodon current-head UI patch screen, 2026-10-21

Reviewed exact upstream merge commits and their changed-file patches:

- [`6fa8cd61e5298c89d973045b19ce46422b23d05a`](https://github.com/mastodon/mastodon/pull/41192), PR #41192, adds screen-reader linkage between the compose textarea and compose hints, marks the field required/invalid from attachment and publish-error state, and returns focus to the textarea after publish errors. The accessibility pattern is transferable, but no local FE change is claimed until the corresponding Soapbox-derived composer path is compared.
- [`56c2f5ed2bda2aab316d05acf4d58948a58f97fa`](https://github.com/mastodon/mastodon/pull/41185), PR #41185, puts Mastodon's discovery/search panel into its advanced multi-column deck and expands route matching for `/deck`. This is tied to Mastodon's deck layout and route architecture; no direct port is identified.
- [`a7e88534b8b392029730670f4374155bfeb855ff`](https://github.com/mastodon/mastodon/pull/41222), PR #41222, moves the firehose media-only toggle into Mastodon's redesigned column menu and removes the legacy header branch. Copying that structural change would risk compatibility with the older FE layouts; no direct port is identified.

These are three exact patch reviews, not three closed matrix lanes. Their relationship to the unresolved predecessor-head reconciliation set has not been joined, so the 26-ref count and other workload counts above remain unchanged. No product source, changelog, test, or deployment change was made in this screen.

## snac2 predecessor range reconciliation - 2026-10-22
- Patch-reviewed all six commits from previous `master` head `0c4f33b24c41fe38a5fb8ace5f72faac36577590` through `b987757ecfdba0346a4f3b80c6f19175ead8d916`; exact SHA dispositions are in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_SNAC2_PREDECESSOR_RANGE.md`.
- The attempted direct `video/mp4` Link attachment conversion was refined and then removed at the reviewed head. Existing local PeerTube fixtures cover Video attachments with nested MP4 Link URLs; no source port. The optional-space `RE:` quote syntax is snac-specific; no source port.
- This closes the explicitly unjoined snac2 `master` predecessor range. The 31-ref predecessor-reconciliation queue recorded above moves from 26 remaining to 25. This does not reconcile the separate 53-ref/52-lane identity mismatch, the two newer historical-window rows, or other overlapping queues.
- No tests, builds, lint, or deployment ran. Do not infer runtime pass from inspected fixtures.