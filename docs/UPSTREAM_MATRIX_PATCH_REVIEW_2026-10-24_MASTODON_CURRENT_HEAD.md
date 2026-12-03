# Mastodon current-head review, 2026-10-24

## Scope and cursor

Source: [official Mastodon commits API](https://api.github.com/repos/mastodon/mastodon/commits?per_page=12).
The latest 12 commits returned in this snapshot were screened by subject; four behavior-bearing diffs were inspected. This is a bounded partial review, not a disposition of Mastodon's full history or the entire matrix.

Screened SHAs:

- `f045f6b43fa813564ddeaeffd8d7736e0ef19835`
- `7bf5136e4e21a1f92ed65ec8c0853d0dbafdda2d`
- `a9a92ba433b220de5baabb03f2e90ff210f55500`
- `131aabcaf1f1f13e0615f8ad2748ab05f966e2c9`
- `aafbc4b6b64bf503d8178823d2b9f36f1f010e3f`
- `8179db49adb98060baa7037b95c196c555ba4257`
- `60de3f82135e87381152db782935626bae856e94`
- `7fec8becae3792559ef8b7fd2f729f574f05f325`
- `bda2d3c418910de56e86b6ec37cad44eb51f3103`
- `08962ec74f56b366c8a10b39f05c681d32cbf59a`
- `b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3`
- `559688e153ce3a50b26e327bfe488743da99f3dc`

## Patch findings

- [`b994c2e`](https://github.com/mastodon/mastodon/commit/b994c2e6e64a569fdbbcb1b32fe4c51a39275eb3) replaces Twitter-text with UTS58 for URL/mention extraction and overlap resolution. Its behavior includes Unicode-domain URL and mention recognition, XMPP and magnet URI handling, and rejecting URL-bearing matches containing `<`; link rendering and preview extraction are tested for parity. This is the strongest candidate for a local compatibility/security comparison. Local parity has not yet been established, so no implementation or closure is claimed.
- [`f045f6b`](https://github.com/mastodon/mastodon/commit/f045f6b43fa813564ddeaeffd8d7736e0ef19835) adds tests for internationalized mentions, URL formatting, and language detection after stripping mentions/URLs. It mainly supplies useful regression cases; local behavior still needs comparison with the UTS58 candidate.
- [`a9a92ba`](https://github.com/mastodon/mastodon/commit/a9a92ba433b220de5baabb03f2e90ff210f55500) adds persisted, permission-filtered server checks and a scheduled runner for migration state, media privacy, rules, Sidekiq queues, Elasticsearch, and software version. Its stale-running recovery is a useful pattern, but the implementation is coupled to Rails/ActiveRecord/Sidekiq/Elasticsearch. It is not a direct port into the Oban-based BE.
- [`7bf5136`](https://github.com/mastodon/mastodon/commit/7bf5136e4e21a1f92ed65ec8c0853d0dbafdda2d) adds the admin presentation and ignore/restore controls for those checks. This is a product/admin UI feature rather than a portable federation fix; no BE/FE change is justified from this diff alone.
- `559688e` adds an `action_category` field to Mastodon warning presets; it has no matching behavior identified in this review and was not patch-reviewed.
- The remaining screened commits are dependency/tooling/translation updates; no application behavior change was identified from their subjects.

## State

- Mastodon: 12 latest commit subjects screened; 4 behavior-bearing diffs inspected; 0 source changes made; UTS58 local parity is the next actionable comparison.
- The historical CSV's PieFed row 635 is already `ordered_gallery_attachment_alt_text_workflow_covered_closed`; this review did not edit it or the existing PieFed follow-up receipt.
- No tests, builds, BE/FE synchronization, or deployment were performed in this review slice.
## Follow-up disposition (2026-10-24)

The UTS58 candidate is closed as already covered rather than a new port: the FE already uses `@agulbra/uts58` for remote-mention extraction, while the BE formatter and rendered-anchor-based RichMedia URL selector preserve separate responsibilities and have focused coverage. The local comparison did not establish a remaining behavior defect, so no UTS58 replacement or duplicate behavior change was made. The Mastodon server-health-check workflow is coupled to Rails, Sidekiq, and Elasticsearch and did not yield a directly applicable repair in this slice.
