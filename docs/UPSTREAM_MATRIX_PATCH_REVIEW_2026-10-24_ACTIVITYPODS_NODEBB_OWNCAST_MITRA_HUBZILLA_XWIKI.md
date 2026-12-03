# Upstream matrix patch review: 2026-10-24

## Scope and checkpoint

This is an incremental review against the current-head matrix snapshot
`UPSTREAM_MATRIX_HEADS_2026-10-23T183604Z_AFTER_BW.csv`. The CSV remains the
source of row identity and status. Its last recorded exact receipt join was
47/53; this pass did not recalculate that join or change the CSV. The separate
legacy ledger and PieFed gallery receipt were left untouched.

This batch screened nine platform heads and patch-reviewed the changes listed
below. It is not a completion claim for the matrix.

## Findings

### Already covered or not transferable

- **NodeBB**: Current head `7e51e555d0a4e6ea251196967cfbdd9ff384d4c3` includes
  release commit `3b778b9b8f39947a60aaa3752c57e53e9206923e`, which coalesces
  concurrent `get` and `getMany` cache misses. The BE's remote-object failure
  fetch uses `Cachex.fetch`; Cachex v3 Courier guarantees one fallback per key
  while concurrent callers await its result. The local failure-cache path
  also applies short transient and longer deterministic TTLs. No separate
  single-flight layer is justified.
  Sources: [NodeBB change](https://github.com/NodeBB/NodeBB/commit/3b778b9b8f39947a60aaa3752c57e53e9206923e),
  [Cachex fallback coordination](https://cachex.hexdocs.pm/3.6.0/reactive-warming.html).
- **ActivityPods**: Head `447325b127c7325b0be1d0a9dbc2783ca0c436e9` adds profile
  photo compression. FE avatar upload already resizes common raster images
  while preserving formats where resizing would be destructive; no safe port
  was identified.
  Source: [ActivityPods change](https://github.com/ActivityPods/ActivityPods/commit/447325b127c7325b0be1d0a9dbc2783ca0c436e9).
- **Owncast**: Head `68fac96cf70cbb45d472de1e242e3fb063c657da` updates Go module
  dependencies. No equivalent Go dependency or affected API was identified in
  BE or FE; this is not a transferable code change.
  Source: [Owncast change](https://github.com/owncast/owncast/commit/68fac96cf70cbb45d472de1e242e3fb063c657da).
- **Hubzilla Superblock add-on**: Commit `663c041f24d0` prevents blocked-channel
  items from being stored and denies selected interactions through add-on
  hooks. That hook contract is specific to Hubzilla. The same policy intent is
  already represented in Unfathomably's inbox, relationship, and notification
  filtering work; no direct port was identified.
  Source: [Hubzilla add-on change](https://framagit.org/hubzilla/addons/-/commit/663c041f24d0).
- **XWiki**: Commit `027496098354af9ba565d0f45be7138c83727747` updates DOMPurify to
  3.4.17. The canonical FE already pins DOMPurify 3.4.17, so no dependency
  change is needed.
  Source: [XWiki change](https://github.com/xwiki/xwiki-platform/commit/027496098354af9ba565d0f45be7138c83727747).
- **Iceshrimp.NET**: The CA-bundle patch was followed by a revert after its
  Alpine base image incorporated the certificate update. Do not transplant
  the temporary Docker workaround. The latest sampled head was
  `24b98730cc43`.
  Sources: [temporary patch](https://iceshrimp.dev/iceshrimp/Iceshrimp.NET/commit/6ec06d401613),
  [revert](https://iceshrimp.dev/iceshrimp/Iceshrimp.NET/commit/24b98730cc43).
- **Castling.club**: Current sampled head `9425d14be5c7` is from June 2026 and
  contains dependency-upgrade history; no post-checkpoint commit was listed.
- **Dokieli**: The sampled head `4c1ff6eadc82` and its latest listed commits
  predate the matrix checkpoint. Their client-side document and annotation
  workflows need a separate patch-level pass before any product lesson is
  claimed.

### Resolved follow-up: link-preview attachments and reply-audience ceiling

Mitra's `cd3ea75324d5` handles FEP-8967 Link attachments without duplicating
URLs already present in post content. FEP-8967 defines an attached `Link` as a
signal for which link should receive preview treatment; optional publisher
preview metadata is not automatically trusted. Source inspection found that
the backend already implements the signal:
`Pleroma.HTML.extract_first_external_url_from_object/1` selects a validated
ActivityPub Link attachment before searching post content, and the rich-media
card path uses that selector before fetching its own preview metadata.
Existing HTML tests cover nested Link destinations; this pass adds a
regression case proving an attached Link takes precedence over an earlier
content URL. No duplicate backend implementation was needed.

Mitra commits `6b19563fc246` and `52c56849e81f` also constrain reply scope and
add subscribers-only audience handling. The `Conversation` and `Subscribers`
visibility forms differ from the local public/unlisted/private/direct model;
do not copy their enum logic blindly. The local reply-audience ceiling is
already enforced by `CommonAPI.get_visibility/3` and
`restrict_visibility/2`. Existing regression tests prove public requests
against private and unlisted parents are narrowed, and followers-only replies
retain the parent's audience instead of widening to the replier's followers.
Mitra's subscribers-only capability has no equivalent local visibility level,
so it is not a safe enum-level port.

Sources: [FEP-8967](https://helge.codeberg.page/fep/fep/8967/),
[Mitra link handling](https://codeberg.org/silverpill/mitra/commit/cd3ea75324d5),
[Mitra reply-scope change](https://codeberg.org/silverpill/mitra/commit/6b19563fc246),
[Mitra subscriber replies](https://codeberg.org/silverpill/mitra/commit/52c56849e81f).

Disposition: both follow-ups are resolved by existing backend behavior and
focused regression coverage; no change to runtime visibility or rich-media
fetching was warranted.

## Result

No BE/FE source, changelog, dependency, or deployment files changed in this
batch, so no release qualification was performed. The next high-value source
work is a one-pass end-to-end audit of FEP-8967 Link attachments and the
Mitra-inspired reply visibility ceiling, followed by a separate Hubzilla
add-on compatibility review if its hook semantics become relevant.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_ACTIVITYPODS_NODEBB_OWNCAST_MITRA_HUBZILLA_XWIKI.md -->

## Addendum: SourceHut microblog.pub reference resolved

The canonical SourceHut `v2` branch log was reached directly. Its newest commit is `9c8693ea555d6363c8e56798df640489fa6b4f44` (`Quick hotfix for retries`), dated 2023-07-14. The official project README identifies GitHub as a mirror, and the canonical branch log confirms there are no 2026 commits in this lane. No current-matrix code delta was found. This supersedes the earlier note that SourceHut ref resolution remained open.

Sources: [official project mirror and repository note](https://github.com/tsileo/microblog.pub), [canonical SourceHut v2 log](https://git.sr.ht/~tsileo/microblog.pub/log/v2/rss.xml).

## Addendum: selected Pixelfed merge behavior decomposition

The Pixelfed #7451 staging merge contains 305 files and 90 component commits;
this is a targeted review of three behavior changes, not a full review of the
merge. The CSV and its PieFed gallery row remain unchanged.

- **Pinned-post visibility:** Pixelfed's pinned-only account-status branch
  omitted its per-viewer scope predicate; the merge adds the same scope filter
  used by its regular paginator. The BE account-controller search found no
  matching pinned-only query to port. Unfathomably's separate group pinned
  timeline uses `pinned_object_ids`; this pass has not established its
  viewer-specific behavior for hidden objects, so that narrow case remains
  open for a focused regression check. No privacy-fix claim is made.
- **Deletion pagination:** Pixelfed replaces offset `chunk(50)` loops with
  `chunkById(50)` where deletion removes rows from the scanned set. Local user
  activity cleanup already uses `Repo.chunk_stream(50, :batches)`, whose pages
  advance by ascending primary-key cursor (`id > last_id`) rather than offset.
  The same skip-under-deletion failure mode is already avoided; no port is
  warranted.
- **Follow/Undo identity:** Pixelfed corrected a singular/plural permalink
  mismatch so Undo references the exact Follow activity ID. Local ActivityPub
  Undo embeds the persisted Follow ID, and existing tests assert that equality
  for both completed follows and pending requests. This interoperability
  invariant is already covered.

No runtime source change was justified by these three comparisons. The 305-file
merge remains partially reviewed; other commit behaviors have not been
dispositioned by this addendum. Source: [Pixelfed #7451 patch](https://github.com/pixelfed/pixelfed/commit/a4b4fb3a583c4de5f603fa03092d580336d208c3.patch).
