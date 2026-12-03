# Upstream Matrix Audit Progress: 2026-10-22

## Reviewed in this slice

- Fedify PR #1299, actorless inbox authentication and stable JSON-LD
  interpretation across verification and queued dispatch.
- GoToSocial's October 21 same-host validation change, including IDNA host
  normalization. The equivalent BE fix is recorded in the Unreleased changelog
  and has focused regression coverage pending execution.

## Dispositions

- Fedify's actorless FEP-7aa9 `FeatureRequest` support is not copied as a
  generic inbox exception. Fedify keeps it opt-in, requires authenticated
  principal evidence, binds the activity ID to the principal's origin, and
  leaves final authorization to the listener. Unfathomably does not implement
  the feature-request workflow, so accepting the activity without that complete
  authorization path would weaken the inbox boundary rather than improve
  interoperability.
- Fedify snapshots remote JSON-LD contexts so signature verification and later
  dispatch use the same interpretation. Unfathomably's supported integrity
  proof verifier uses bounded JCS verification and intentionally does not
  dereference attacker-selected JSON-LD contexts, so this framework-specific
  change has no direct implementation to port in this slice.
- The GoToSocial same-host change transfers directly: IDNA-equivalent Unicode
  and punycode hostnames now compare consistently while malformed or
  single-host inputs still fail closed.

## Qualification state

- Focused regression test: pending.
- Full matrix total and remaining count: unchanged by this slice; this receipt
  records two reviewed upstream heads, not completion of the matrix audit.
- Deployment: not performed in this slice.

## Current-head refresh and additional patch reviews (2026-10-22T20:58:20Z)

- Refreshed all 54 matrix branch refs through their public host APIs into
  `UPSTREAM_MATRIX_HEADS_2026-10-22T205820Z_HTTP.csv`: 52 resolved and two
  unresolved. FediGroups' API response did not expose a SHA behind its
  anti-bot response; microblog.pub's SourceHut ref remains unavailable.
- Twenty branch heads differ from the saved 2026-10-21T2151Z inventory. Head
  refresh is not patch review; the earlier `14/54` review count must be
  reconciled by exact SHA before it is used as a current numerator.
- Reviewed current heads for ActivityPods (`447325b127c7325b0be1d0a9dbc2783ca0c436e9`),
  Discourse (`ed3278ea76b63c78a6e0979c4a9bb2a9ac6f4255`), and Pleroma
  (`256c493ec6935ccc9994d3c3b1126cba779bce12`). ActivityPods' avatar upload
  bounds are already present locally; the Discourse flair CSS has no local
  counterpart. The Pleroma sequence cleanup was ported in a non-cascading BE
  migration and changelog entry.
- No tests, database migration, or deployment were run in this slice.

## Current-head follow-up (2026-10-22)

- Screened 12 additional live project heads: Gancio, XWiki, Mastodon, Misskey,
  BookWyrm, PeerTube, Pixelfed, WordPress ActivityPub, Manyfold, NeoDB,
  Mobilizon, and Forgejo. This is an additive count for this follow-up only,
  not a revised total for the full 54-project matrix.
- Retrieved and screened the 12 Gancio beta.8 component patches. The incoming
  Location coercion overlaps the existing optional float cast; the remaining
  potentially relevant comparisons are remote-event action gating, runtime
  application actor IDs, event-list cache invalidation, and image-copy behavior.
- No direct product source change was justified by this batch. Release-only,
  localization-only, framework-specific, and unrelated UI/container changes
  were recorded with their exact dispositions in the current-head receipt.
- Re-attempted the focused WAFRN test. A no-space drive alias fixed Make's path
  parsing, but native Windows compilation stops in `majic` at missing
  `arpa/inet.h`; the test did not execute. Continue qualification on Linux.

## Akkoma and Iceshrimp.NET current-head dispositions - 2026-10-22

- Akkoma `AkkomaGang/akkoma@a69f0b9e328dd6c12bf4a308892041035408d03a` changes only `.woodpecker/publish.yml`: it removes the Debian Bullseye release/build variant while retaining Bookworm and Ubuntu Jammy artifacts. No runtime or federation behavior is involved; no product-code port is warranted.
- Iceshrimp.NET `iceshrimp/Iceshrimp.NET@6ec06d40161368f358826e81621e5398a87aa09f` adds `apk add ca-certificates` to its Alpine runtime image. The matching concern is already addressed in Unfathomably's Ubuntu BE image: both build and runtime stages install CA certificates and enforce the configured minimum package version in `Dockerfile`. No source change is warranted.
- These are exact head/diff dispositions, not a refreshed overall completion count. No product source, changelog, build artifact, or live node changed in this review slice.

### Current-head patch review update (2026-10-22)
Reviewed and dispositioned the three exact current-head commits previously missing SHA-matched patch receipts in Batch L. All three were already compatible or specific to WordPress Gutenberg, so no BE/FE code change or deployment was warranted. This is not closure of the broader matrix audit.


### Current-head follow-up (2026-10-23, Batch M)
Exact Hubzilla and Funkwhale head diffs were reviewed and contain only a version-string update and Persian locale updates, respectively; neither warranted a product change. FediGroups' maintainer Gitea page surfaced an indexed master-head candidate, but its API/raw/commit routes remain bot-gated, so exact patch review and live-currentness remain open. The Friendica focused test attempt still stops before assertions in Windows :gun/erlang.mk platform detection. Iceshrimp.NET patch content remains sign-in gated. No product code or deployment changed.


### Linux qualification environment check (2026-10-23)
Midcom was verified under its pinned SSH identity as Linux with 118 GB free. It has Docker but no local images and no host mix/elixir; no image, package, or project copy was installed. This is not a test pass. Friendica and GoToSocial focused qualification remain open.


### FE native-world delete return path (2026-10-23)
Confirmed the status reducer uses Immutable.fromJS, while the delete-return resolver had only been tested with plain JSON. It now converts Immutable maps to plain data before schema parsing, preserving the Worlds resolver route after a successful delete. Added an Immutable.fromJS regression case. Focused Vitest result: 1 file, 5 tests passed. Updated the FE Unreleased changelog. No BE source or live deployment changed.
- 2026-10-23 01:01:05 UTC: Scoped current-head review of Wanderer `decc55787ba063216bc5068bc1c525c8c0dfd826` recorded in `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_WANDERER_CURRENT_HEAD.md`. Ownership, ActivityPub content sanitization, private-reply audience boundaries, autocomplete HTML sinks, and trusted-proxy IP forwarding yielded no demonstrated port. No matrix count changed because this SHA was not joined to an exact predecessor head; no tests or deployment ran for this review.
- 2026-10-23: Resolved the previously sign-in-blocked Iceshrimp.NET current head using its public Forgejo API. Exact signed SHA `24b98730cc438e849e4749c9eac4443c39fd7505` removes two Alpine CA-package install lines after base-image updates. No port: canonical BE is Ubuntu 22.04 and enforces a minimum `ca-certificates` version in build/runtime stages. Review receipt: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_ICESHRIMP_NET_CA.md`. Counts unchanged pending exact predecessor-head join; no build/test/deploy ran.
- 2026-10-23: Patch-reviewed the five newest GoToSocial commits at upstream head `311cecaeb6e302509c847d20e21185a7ec41d28d`. Its URI-origin checks substantially overlap existing IDNA-aware BE identity/origin validation and fetcher containment; no blanket extra rule ported because cross-origin canonical redirects and external/multi-author metadata are supported. GoToSocial-specific AP-URL diagnostics, embedded ACME, Go/Alpine toolchain changes, and one migration-start message have no demonstrated direct port. Full dispositions: `docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_GOTOSOCIAL_CURRENT_HEAD.md`. Counts unchanged pending predecessor-head join; no tests/build/deploy ran.

## 2026-10-22 - Friendica current head

- Reviewed the eight latest commit nodes through 7f4568c91c65fc0ac0df75a75fc9e6696c9e3604 on Friendica develop.
- Confirmed Friendica's PeerTube remote-item fallback is already covered by Unfathomably's native-object resolver and a PeerTube-URL controller regression case; the GD memory guard, union-query cursor, release sync, and rio contrast changes have no direct patch to port.
- Review: docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_FRIENDICA_CURRENT_HEAD.md.

## 2026-10-22 - Iceshrimp.NET patch reconciliation

- Resolved the conflicting access records for 24b98730cc438e849e4749c9eac4443c39fd7505 using official commit-list, contents, tree, and blob endpoints. The exact two Dockerfile removals are now confirmed; the BE Ubuntu CA-package policy is unaffected.
- Patch review: docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_ICESHRIMP_NET_CA.md and its reconciliation addendum in docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_HEAD_DELTA.md.

## 2026-10-22 - FediGroups current head

- Confirmed and reviewed FediGroups master head 131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0 and its Elefren fork update through read-only Git smart-HTTP after web/API routes presented Anubis challenges. No portable federation behavior change was found.
- Review: docs/UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_FEDIGROUPS_CURRENT_HEAD.md.

## Matrix continuation 2026-10-22 (BookWyrm current head)

- Reviewed exact BookWyrm `main` head `45c86b12d3475e1a0a52ccd25d40b1973a41f367` and patches for list search/filtering, distinct reviewer counts, status deletion redirect, global Series identity, locale updates, and the aiohttp pin.
- Checked CVE-2026-86113 against local book ownership. BookWyrm's described sequential-ID ReadThrough lookup has no local counterpart: Unfathomably's `BookShelfEntry` API scopes writes and row selection to the authenticated user, and the existing ownership regression exercises forged owner IDs. No source fix warranted.
- No tests/build/lint/deployment run. Exact report: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_BOOKWYRM_CURRENT_HEAD.md`. Remaining matrix counts are unchanged pending canonical receipt reconciliation.
- Operational note: user reported a brief simultaneous Proxmox1/Proxmox2 outage. No server log or service-health check was performed in this audit slice; correlate any availability messages with that event rather than assuming application failure.
### Current-head refresh and dispositions (2026-10-23T014710Z)

- Refreshed all 54 configured matrix branch refs; all 54 resolved. Receipt:
  `UPSTREAM_MATRIX_HEADS_2026-10-23T014710Z_HTTP.csv`.
- Patch-reviewed five exact current heads: Discourse moderation appeals,
  Discourse ActivityPub French translations, Misskey sanitize-html security
  pin, Castling.club dependency/toolchain updates, and Fedify authenticated
  principals plus actorless FeatureRequest/context snapshots. No new product
  source change was justified. Detailed SHAs and comparisons:
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23T014710Z_CURRENT_HEADS.md`.
- WAFRN poll-vote cross-check confirmed inbound Note-to-Answer conversion and
  outbound Answer-to-Note serialization are already covered locally. Pleroma
  develop remains at its previously reviewed SHA.
- The Fedify Batch H signature-document regression remains unqualified after
  the recorded Windows `erlang.mk` path failure. No test/build/deployment pass
  is claimed. The remaining refs still need exact joins to review receipts.