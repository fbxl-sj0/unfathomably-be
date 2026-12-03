# Unfathomably peer-matrix delta, 2026-09-28

This is an in-progress audit note, not a claim that the full matrix is complete.

## Fedify September security follow-up

- Screened 183 official Fedify commit subjects in the September 2026 window.
  Selected security patches and advisories were reviewed; the remaining
  commits are not represented as patch-reviewed.
- Fedify's redirect SSRF advisory prompted a local transport audit. Tesla
  validates public-only redirect hops, but Hackney's native redirect option
  could bypass that middleware. Native redirects are now disabled for
  public-only requests, with focused tests; the change is deployed on both
  application nodes.
- Inbox JSON now has a 16 MB reader limit independent of the larger media
  upload limit. A focused oversized-body regression and strict production
  compile passed before rolling deployment to both nodes. This does not
  address oversized remote response documents; that outbound path remains an
  explicit follow-up to Fedify's remote-document advisory.
- The installed Hackney dependency exposes `max_body_size` in its HTTP/3
  implementation. That observation does not establish a pre-buffer limit for
  ordinary HTTP/1.1 or HTTP/2 fetches, and a check on a completed Tesla body
  would not bound peak memory. The outbound fix needs adapter-level bounded
  reading across the active transports, not a late parser check.
- Fedify's September 27 key-document ownership advisory remains a separate
  signature-path audit item. Existing local tests require separate key
  documents to be linked by the claimed actor, but those tests alone do not
  prove every key-resolution path is safe.

Primary sources:

- https://github.com/fedify-dev/fedify/security/advisories/GHSA-mc44-6cfg-2v6w
- https://github.com/fedify-dev/fedify/security/advisories/GHSA-q9f8-5hc7-898f
- https://hackney.hexdocs.pm/hackney.html

## September 28 Ghost and Funkwhale follow-up

- Ghost ActivityPub: screened all eight commits since September 20; they are
  dependency and build-maintenance updates. Ghost core: screened 86 commit
  subjects in the same interval and inspected its external-request IP policy,
  favicon probe, and Admin cache invalidation patches. Ghost core
  [`20d3f792`](https://github.com/TryGhost/Ghost/commit/20d3f792bf)
  exposed a local outbound-address gap: IPv4-translated IPv6 could conceal a
  private IPv4 destination, and deprecated IPv4-compatible IPv6 was not
  rejected in full. `Pleroma.HTTP.PublicAddress` now handles both, with
  URL-level and literal-address regressions. Ghost's separate favicon request
  routing remains a call-site audit, not a claimed parity result.
- Funkwhale: inspected `484c765b`, `e8a280fd`, and `a00b777f` through the
  official repository API. Its Audio patch adds an HTML-first URL and playable
  attachment for Mastodon. Unfathomably already retains uploaded Audio
  attachments, and now puts the negotiable local post URL before the playable
  link for public Audio while leaving non-public URL ordering unchanged. Its
  historical library/listen scan is not copied: a bounded,
  privacy-aware discovery design is still needed. Its broad delivery fanout
  does not justify sending to unverified domains from our publisher.

## Funkwhale

The official GitLab repository API at
`https://dev.funkwhale.audio/api/v4/projects/funkwhale%2Ffunkwhale`
reported 308 commits on `develop` dated in 2026 through September 28. All 308
titles were screened. The patches below were inspected; the other commits are
not represented here as patch-reviewed.

| Commit | Disposition |
| --- | --- |
| `63aa54cf` | Adapted the visibility lesson: Unfathomably music browse and search now require a public Create recipient as well as a public current object. |
| `fda664b1` | Already bounded differently: HTML canonical recovery in `Pleroma.Object.Fetcher` makes at most one follow-up fetch because the recovery option is removed before recursion. |
| `d7a1e727` | No direct port: local music-library management is owner-scoped, and Funkwhale's service-actor permission branch is specific to its actor/user model. |
| `0976a700` | No direct port: the object fetcher already accepts ActivityPub JSON and retries HTML negotiation with `application/activity+json`. |
| `4b43d21f`, `92d94593` | Pending comparison with Unfathomably's outbound reachability and delivery queues. |
| `e8a280fd` | Pending comparison with follower and shared-inbox fanout; the earlier Funkwhale disablement in `92d94593` was later reversed. |
| `484c765b` | Adapted for public native Audio: the object URL leads browsers to the local post, precedes the playable media link, and keeps the uploaded audio attachment. Non-public Audio retains its direct media URL first. |
| `a00b777f` | Pending review of bounded historical library/listen discovery and its privacy implications. |

Do not treat this title screening or the selected patch review as a complete
Funkwhale audit. Future passes should begin with the pending rows above and
continue through the remaining 2026 commits as needed.

## FediGroups

The service's own help and home pages at `https://about.fedigroups.social/`
document approved followers, follower-only boosts, and optional private
boosts. They do not identify a source repository. The `group-actor` repository
found elsewhere has not been proven to be the current FediGroups service, so
no source-head or commit-review completion is claimed for FediGroups.

<!-- end of UPSTREAM_MATRIX_DELTA_2026-09-28.md -->

## Audio discovery follow-up

- Funkwhale `63aa54cf` also motivated an Audio-object discovery guard: public browse and search now require a public recipient on the enclosing remote Create, not just a public-looking Audio object. A focused regression test covers both paths.
- Funkwhale `4b43d21f` and `92d94593` do not need a direct port. The existing publisher worker already snoozes known-unreachable inboxes with bounded backoff and retries after reachability recovery, preserving delivery rather than dropping it.

## BookWyrm September 2026 delta

- The official `main` history contains 114 commits from 2026-09-01 through 2026-09-25. This pass inspected the patches for `43d4a1fc10bc`, `53f663aa0365`, `ff634bc74be4`, `f6231b8e3755`, `ad23877afd2b`, `f63f38924a37`, `7c86c75bbaa4`, and `44c39bd8150e`; the remainder of that range is not yet patch-reviewed.
- `ad23877afd2b` exposed an interaction authorization pattern worth adopting: `CommonAPI.repeat/3` now checks that the requesting actor can see the target object before creating an Announce. Favourite and unfavourite already had this guard. Focused tests cover private refusal and public success.
- `43d4a1fc10bc` is a BookWyrm nginx route-boundary correction. Audit Unfathomably's active proxy and login throttling separately before claiming parity; no direct nginx patch was copied.
- `53f663aa0365` repairs BookWyrm's work/edition form model selection. The concept is relevant to Worlds books, but requires a separate workflow review rather than a literal template port.
- `ff634bc74be4` fixes a Django template variable collision during rating localization. No equivalent Elixir or React defect has been demonstrated.
- `f6231b8e3755` changes BookWyrm's shelf-book foreign key and cache invalidation during merges. Our book-library storage model differs; do not copy its cascade rule without an ownership and deletion audit.
- `f63f38924a37` reuses a parsed RSA signing key across a broadcast. Publisher-side key reuse remains a performance review candidate, not an implemented claim.
- `7c86c75bbaa4` makes deleted follow requests idempotent in BookWyrm. Local follow-request cleanup needs a separate parity check.
- `44c39bd8150e` restores actual 403/500 HTTP statuses for custom error pages. Review local fallback rendering and API error paths before closing it.

### BookWyrm error-status follow-up

- `7c86c75bbaa4` is already covered for extant requesters by the Mastodon
  follow-request reject endpoint's idempotent cleanup test. A deleted account
  ID returns the Mastodon-compatible 404 instead of BookWyrm's browser
  redirect; that difference is intentional.
- `44c39bd8150e` exposed a separate local status defect: an unknown
  `/.well-known` discovery URL returned the SPA shell with HTTP 200. The
  fallback now returns 404 for unmatched discovery paths while preserving
  normal client-side routes. Focused controller tests cover both cases.

## BookWyrm proxy and route follow-up

- `e5c7ae50c331` prompted a local forwarded-IP trust audit. Unfathomably now accepts forwarded client addresses only from explicit `RemoteIp :proxies`; reserved private networks remain header-chain traversal hints, not trusted TCP peers. The shared LAN-specific `:clients` default was removed, and direct-LAN spoofing plus trusted proxy chains have regression coverage. The live HA site lists its three Caddy peers in node-local runtime config.
- `d04cd5ebdaf7` fixes unescaped optional `.json` regexes in BookWyrm's Django router. Unfathomably's Phoenix router has no equivalent regex-based `.json` route in its route definitions, so this is a documented non-port rather than a speculative change.

## PeerTube security delta (master, 2026-09-20 through 2026-09-28)

- Screened all 22 commit subjects in the interval. `develop` was inactive after September 16, so this slice uses the maintained `master` branch.
- `6a1588e3c35c` and `454cdfa61a1b`: PeerTube bounded remote JSON-LD work and federation input. Unfathomably's forwarded-proof path deliberately never runs remote JSON-LD canonicalization; it instead re-fetches and validates the canonical HTTPS activity. The remaining local gap was an unbounded base64 decode of the untrusted legacy proof marker. The marker is now bounded before decoding, with a regression test.
- `3f6506f9a31e`: protected playlist URL disclosure requires a separate privacy review of local playlist discovery; no PeerTube code was copied or behavior claimed without verifying the local path.
- The remaining security/privacy commits are not marked complete by this focused slice. Continue the matrix review before closing the overall audit.

### PeerTube URL-search privacy follow-up

- Reviewed `3f6506f9a31e` and `60166629b639` against the local Worlds discovery and URL resolver. The video playlist catalog returns only public federated Playlist metadata and does not enumerate member video URLs, so PeerTube's protected-playlist URL fix is not a direct port.
- PeerTube's URI-search fix reinforced a separate local boundary: a URL lookup must check the resolved status's visibility, not assume the resolver enforced the viewer's access. `NativeObjectResolver` now applies `Visibility.visible_for_user?/2` to ATProto bridge results, matching its existing Create-backed ActivityPub path. Focused tests cover hidden and visible results.
- PeerTube's additional privacy commits and the broader platform matrix remain open for review.

## Focused qualification checkpoint, 2026-09-28

- Fedify GHSA-q9f8-5hc7-898f: the existing HTTP-signature identity check rejects an actor document whose ID does not match the resolved actor. Added a regression test for the forged-document case.
- Wanderer private route disclosure: native resource resolution now requires an anonymous fetch for objects without an explicit public audience, and uses that public response rather than a privileged cached copy.
- Wanderer missing-author indexing lesson: Meilisearch document conversion now tolerates missing or malformed publication dates and skips malformed content without aborting a batch.
- WordPress ActivityPub blind-recipient handling: outbound object and activity rendering already removes `bto` and `bcc`; no duplicate implementation was added.
- FE map coordinates: zero-valued coordinates already survive the native route UI path; no FE change was needed in this checkpoint.
- Isolated social-b test copy: 8/8 Meilisearch tests passed with an exact loopback allowance for the test service; 39/39 signature and resolver tests passed without that allowance. The production database and HTTP allowlist were not changed.

This is a focused disposition, not completion of the full peer-commit matrix.
## BookWyrm, Manyfold, Wanderer, and NeoDB follow-up (2026-09-28)

- BookWyrm's OpenLibrary `search.json` correction and invalid-ISBN safeguards
  are already represented by the native catalogue endpoint and checksum checks.
  The work/edition distinction is already preserved in book candidates and
  shelf entries. Follow-request rejection merits separate semantics review;
  it was not copied as an unconditional state change.
- Manyfold's server-actor discovery and RFC 9421 advertisement are already
  present. Its creator/collection permission checks target editable linked
  records, while our native model fields are text, so the same guard would
  reject no meaningful privilege escalation here.
- Wanderer's radius validation is not directly portable because our Worlds
  discovery has no radius filter. Its search-initialization crash fix prompted
  a comparable external-index response boundary: Meilisearch HTTP errors and
  malformed payloads now return ordinary errors instead of raising.
- NeoDB's XRD WebFinger fallback is already covered, including a mismatched
  JSON content type. Its alias-actor merge and stale-index reconciliation
  need a separate data-migration design before any direct port.

Sources: https://github.com/bookwyrm-social/bookwyrm/commit/f415a5f470,
https://github.com/manyfold3d/manyfold/commit/67e2bd3565c10b2bd4457156d966b9f21ff3904e,
https://github.com/open-wanderer/wanderer/commit/d8a6a4da81,
https://github.com/neodb-social/neodb/commit/7bbd81503f,
https://github.com/neodb-social/neodb/commit/a1335c2ed0.
