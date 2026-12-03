# Current-head source crosswalk status

Date: 2026-10-20

The latest-head counts are not yet reconciled across the behavior matrix,
source catalog, and patch-review receipts. Do not report a single current
completion percentage until these identities are joined by canonical project,
repository, branch, and full commit SHA.

## Conflicting source counts

- The current-head review receipt describes 52 behavior lanes: 51 repository-
  backed lanes and one FediGroups behavior-only lane.
- `UPSTREAM_MATRIX_COVERAGE_2026-10-01.csv` contains 53 source-catalog rows.
  Its metadata/provenance fields are complete for 52 rows; FediGroups is the
  unverified mapping. The source-catalog-to-behavior-lane crosswalk is missing
  one repository identity.
- The current-head review receipt reports 50 concrete results from 51
  repository lanes, but does not persist the complete per-repository result
  table needed to reproduce that count.

## Independent registry-based head lookup

A read-only GitHub API pass queried the 50 metadata-complete GitHub rows from
the source catalog, excluding Funkwhale (official GitLab source) and
microblog.pub (official SourceHut source). It returned 33 commit heads and 17
HTTP 404 responses. A 404 is a repository/branch mapping failure here, not
evidence that a project has no newer commit.

The following 17 historical GitHub catalog mappings returned 404 in that
query:

- Flohmarkt
- Forgejo
- Gancio
- GoToSocial
- Hubzilla
- Hubzilla addons
- Iceshrimp JS
- Iceshrimp.NET
- Mitra
- Mobilizon
- PieFed
- Pleroma
- Sharkey
- snac2
- Streams
- Vervis
- WAFRN

This is the number of failures in that particular query, not the current
number of unresolved projects. `UPSTREAM_MATRIX_SOURCE_CORRECTIONS_2026-10-18.md`
and later project receipts already establish canonical alternatives for at
least nine of these names, including Codeberg, Framagit, and other official
forges. Those corrections must be joined back to the catalog before counting
remaining mapping work; the exact unresolved count is currently unknown.

## Official head refresh batch 1

The following nine projects from the historical 404 set were queried through
their current canonical forge APIs on 2026-10-20. The commit message and source
diff were reviewed where indicated; head acquisition alone is not counted as
a patch review.

| Project | Canonical source | Current head | Current-head disposition |
| --- | --- | --- | --- |
| Gancio | `framagit.org/les/gancio` | `f5fab326ead2826a669f4a5b37a2f8ca5510a610` | Adds private event metadata/plugin APIs. No direct port: local federated events already have canonical ActivityPub IDs, and no local importer/plugin consumes private metadata. |
| Hubzilla core | `framagit.org/hubzilla/core` | `95a57660bf2a51077140b067067ac32973dee9c9` | Version `11.4.2` metadata only. |
| Hubzilla addons | `framagit.org/hubzilla/addons` | `d8d774098c61af126df4d29564555033b6749a23` | Existing malformed-recipient disposition: local recipient normalization already rejects non-string delivery targets. |
| Mitra | `codeberg.org/silverpill/mitra` | `94f86de087ed287cdca364af8e24fadcd8010dc5` | `FEDERATION.md` documentation update only. |
| Vervis | `codeberg.org/ForgeFed/Vervis` | `08ce4d8018a88d85618cde70a524dc5a2b3bb567` | Removes mirror links in the UI; no federation behavior. |
| WAFRN | `codeberg.org/wafrn/wafrn` | `0e1d009ac19ffc6a3d81560d7c8567eeb1f86847` | CSS-only Woot presentation fix. |
| GoToSocial | `codeberg.org/superseriousbusiness/gotosocial` | `d02dc1533a89aa71aed9235ececfc6676795693f` | Existing disposition: malformed JSON handling in the AP-URL admin debug view has no matching local UI surface. |
| Flohmarkt | `codeberg.org/flohmarkt/flohmarkt` | `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` | Existing disposition: tag-cloud DOM preservation is marketplace-UI-specific. |
| snac2 | `codeberg.org/grunfink/snac2` | `b987757ecfdba0346a4f3b80c6f19175ead8d916` | Reverts the snac2 `video/mp4` Link-to-attachment special case. Exact patch reviewed in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_SNAC2.md`; no direct local port. Previous crosswalk head was `0c4f33b24c41fe38a5fb8ace5f72faac36577590`, so intervening head history remains unjoined. |

These nine head lookups reduce the unrefreshed portion of this particular
historical failure set to eight. Other source-correction notes may already
resolve some of those identities; reconcile them before calling eight the
remaining mapping count.

The matrix's historical status counts (18 full, 2 partial, 31 untouched) are
therefore a last recorded snapshot, not a verified current count. The next
reconciliation must first join existing canonical-source corrections to the
catalog, identify which of the 17 query failures remain unresolved, map patch
receipts to canonical current repository heads, and identify the extra
source-catalog row before updating lane totals.

## Official head refresh batch 2 and source-mapping reconciliation

The eight remaining projects from that historical 404 set now have canonical
source/head references. Combined with batch 1, all 17 old GitHub mapping
failures are resolved as repository lookups. This does not resolve the separate
one-row source-catalog-to-behavior-lane identity mismatch or reconcile all
current-head patch dispositions.

| Project | Canonical source / branch | Current head | Exact-head disposition |
| --- | --- | --- | --- |
| Forgejo | `codeberg.org/forgejo/forgejo`, `forgejo` | `bc026461c75f18af5c5f60f554284ecfdb6ab59c` | Xorm dependency update in `go.mod`/`go.sum`; no federation behavior to port. |
| Iceshrimp JS | `iceshrimp.dev/iceshrimp/iceshrimp`, `dev` | `feee759dc4e8b54c96917a82da654589f490c5cb` | Already reviewed: forcing signed AP fetches would reduce compatibility; see the Iceshrimp JS receipt. |
| Iceshrimp.NET | `iceshrimp.dev/iceshrimp/Iceshrimp.NET`, `dev` | `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9` | Already reviewed: client-update wording only. |
| Mobilizon | `framagit.org/kaihuri/mobilizon`, `main` | `f2590486f6ee056f01fa05412a16f9a08c65357e` | Already reviewed: release preparation; no newer head. |
| PieFed | `codeberg.org/rimu/pyfedi`, default branch | `ffb449c31f1fe871579ed653f5d1b79666e92371` | Adds a custom `og_image_url` field to PieFed's post-creation API. Local link cards are derived and proxied from page metadata; this API-only field has no ActivityPub wire equivalent and would create a new remote-image trust boundary, so no direct port is selected. |
| Pleroma | `git.pleroma.social/pleroma/pleroma`, `develop` | `687fa6e1b222ec3ebd1d7eb400b579ea86333312` | Installation documentation only; no backend behavior change. |
| Sharkey | `activitypub.software/TransFem-org/Sharkey`, `develop` | `752a392d3b0fc1d98d1909864e1520f5ac0935af` | Already reviewed: Node/pnpm/toolchain updates only. |
| Streams | `codeberg.org/streams/streams`, `release` / `dev` | `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e` / `d7cf0472b7fef9052600d6f20ed8822c2dc51735` | Both branch heads still match prior receipts. The dev commit preserves array-valued verbs but selects only the first array-valued object; the release merge also changes group-activity serialization. See `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_STREAMS.md`; its first-only object behavior is not a safe general port. |

The PieFed API change is a new exact-head disposition, not a full PieFed lane
closure. No product-source patch was justified by this eight-head refresh.

## snac2 predecessor-range correction - 2026-10-22

The six commits from `0c4f33b24c41fe38a5fb8ace5f72faac36577590` through `b987757ecfdba0346a4f3b80c6f19175ead8d916` have now been patch-reviewed. The intervening `video/mp4` Link attachment experiment ends in an explicit revert; no local source change is selected. Exact dispositions: `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_SNAC2_PREDECESSOR_RANGE.md`. This supersedes the earlier statement that this snac2 range remained unjoined; it does not resolve the broader catalog/lane or historical-row crosswalks.