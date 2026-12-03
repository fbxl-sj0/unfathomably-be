# Current-head matrix review: Wanderer, Hollo, Loops, and Vervis

Review date: 2026-10-24

## Wanderer

Current head observed: `decc55787ba063216bc5068bc1c525c8c0dfd826`.

The recent 12-commit head window was screened. Patch review focused on the
attachment interoperability change `0f29311ce049079284965f72432aaf3b25ff08b7`
and the trail-list editor change `89559a9e4a3e7a6a3c482147fcaf2f63c67e1881`.

- The attachment change preserves one-element arrays when serializing a trail,
  summit-log, or list attachment, and accepts a peer bare object form. The BE
  already normalizes single incoming attachment objects to lists in its
  ActivityPub object validator. Outbound rendering passes stored object data
  through to JSON, where Elixir list values remain arrays. No serialization
  change is needed.
- The trail-list editor excludes already-selected trail IDs in the server
  search filter before limiting results. The FE has an account-list editor but
  no Wanderer trail-list membership editor, so applying this filter to account
  IDs would be the wrong behavior. A native trail-list participation workflow
  remains a separate product capability, not a safe patch from this commit.
- The visitor-IP-to-PocketBase, drawn-track segmentation, and bounded plugin
  reference changes were subject-screened only. Their PocketBase, track-editing,
  and plugin boundaries have no established direct local owner.

The backend ffprobe path analyzes local upload files with an explicit
`file,pipe` protocol whitelist and a bounded read-only command helper. This
does not expose the SFTP handler implicated by CVE-2026-107675 through that
path. The installed ffprobe/ffmpeg versions on live hosts were not checked, so
this is not a host-package or deployment clearance.

## Hollo

Current head observed: `d94cffa436e66325e27d72425dd98645c33aa3b1`.
The change updates `file-type` from 22.1.1 to 22.2.0 and refreshes its lockfile
dependencies only. No matching `file-type` dependency was found in the BE or
FE package and lock manifests searched for this review. No local version bump
is applicable.

## Loops

Current head observed: `0d2a881e459327ff5d551850ec55664e29717982`.
The change advances the Loops image build argument from FFmpeg 9.0.1 to 9.0.2.
FFmpeg lists 9.0.2 as the latest stable 9.0 release, but the published
CVE-2026-107675 advisory describes missing SFTP host-key verification through
9.0.2. The local BE call path restricts ffprobe to `file,pipe`; no FFmpeg
version change is justified by this commit alone. Do not infer that the live
host package is patched without a separate inventory.

## Vervis

Current head observed: `08ce4d8018a88d85618cde70a524dc5a2b3bb567`, dated
2025-06-18. The patch changes only `templates/widget/revision.hamlet`, removing
links labeled as mirrors after the upstream moved to Codeberg. It changes no
federation behavior.

## Disposition and limits

- No BE or FE source change was justified by these commits.
- No changelog entry was added because there is no product behavior change.
- No tests or builds were run.
- The prior matrix receipt-to-head join of 47/53 remains the last verified
  count; it was not recomputed in this pass. The 53-ref/52-project corpus and
  the unresolved SourceHut microblog.pub ref remain open work.

## Primary references

- [Wanderer attachment change](https://github.com/open-wanderer/wanderer/commit/0f29311ce049079284965f72432aaf3b25ff08b7)
- [Wanderer trail-list editor change](https://github.com/open-wanderer/wanderer/commit/89559a9e4a3e7a6a3c482147fcaf2f63c67e1881)
- [Wanderer observed head](https://github.com/open-wanderer/wanderer/commit/decc55787ba063216bc5068bc1c525c8c0dfd826)
- [Hollo observed head](https://github.com/fedify-dev/hollo/commit/d94cffa436e66325e27d72425dd98645c33aa3b1)
- [Loops observed head](https://github.com/joinloops/loops-server/commit/0d2a881e459327ff5d551850ec55664e29717982)
- [Vervis observed head](https://codeberg.org/ForgeFed/Vervis/commit/08ce4d8018a88d85618cde70a524dc5a2b3bb567)
- [FFmpeg 9.0.2 release information](https://ffmpeg.org/download.html)
- [CVE-2026-107675 advisory](https://github.com/advisories/GHSA-vv62-hhh4-f6vv)
