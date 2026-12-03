<!--
  Project: Unfathomably upstream maintenance
  File: UPSTREAM_MATRIX_NODEBB_REVIEW_2026-11-30.md
  Purpose: Record the exact-SHA NodeBB closeout and local applicability decisions.
  Responsibilities: Pin the reviewed window, summarize dispositions, and state the next project.
-->

# NodeBB review closeout, 2026-11-30

## Source window and accounting

The pinned matrix window contains 62 commits, from `7e51e555d0a4e6ea251196967cfbdd9ff384d4c3` through `02180152d8928b779f06065ac19fa948666120d9`. NodeBB `master` then advanced through `a85fd9664fb9197ac682992dc6c6a6f9c6efe52e`, adding nine commits. The complete current window is **71 unique commits**. The exact SHA inventory and disposition for each commit are in `rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/NodeBB-review-2026-11-30.tsv`.

All 71 commits now have a full-SHA disposition: **71 reviewed, 0 implemented, 0 remaining**. The previous matrix row credited six reviews, but only the grouped-chat indicator commit `b04f482eb068e9421bed35c335232164a27fc5b5` had an identifiable receipt. That commit was not reread. The other five prior identities could not be recovered, so the closeout uses the exact 71-row receipt and does not add those aggregate credits on top.

The earlier NodeBB audit covers a different September 22 to October 1 window and has no SHA overlap with this October 24 to November 29 inventory. It remains separate.

## Applicability findings

No source change was needed. The security and data-handling changes either address NodeBB-only behavior or match protections already present in this codebase:

- NodeBB's unsafe redirect fix has no uncovered counterpart here. The BE only redirects cached actors to credential-free HTTP(S) actor IDs, OAuth callbacks are allowlisted, and FE return paths are restricted to local URLs.
- NodeBB's email enumeration fix matches the generic OAuth credential response already used by the BE. Password-reset responses also do not disclose whether an account exists.
- NodeBB's registration `uid` fix has no local input path: registration changesets cast an explicit field allowlist that excludes `uid`.
- The chat restore XSS fix has no open markup path: `ChatMessageContent` sanitizes restored and cached content with DOMPurify at render time.
- Proxy identity handling is already stricter: the BE only trusts forwarded addresses from configured proxy CIDRs.
- NodeBB's private custom profile fields, topic ACLs, Redis counters, Mongo zset indexes, Redis index initialization, and purge hooks have different data models. This service uses ActivityPub profile fields, audience-based status visibility, PostgreSQL, and Ecto migrations.
- NodeBB's admin Socket.IO migration is already represented locally by HTTP admin APIs. Its chat notifications, edit marker, purge button, and modal sizing need product behavior or data not present in the local chat model.
- The remaining release notes, version increments, dependency updates, test maintenance, Docker/Corepack edits, and ESLint changes do not transfer to the local BE/FE stack.

The registration approval email-verification option was also checked against the current local configuration: account activation and admin approval are separate settings, currently configured as activation off and approval on. No new setting was required.

## Closeout state

No BE or FE source file changed for this NodeBB window. No build, test run, or deployment was part of this audit. The prior canonical trees remain dirty and were preserved.

Updated matrix counts (Total / Reviewed / Implemented / Remaining):

| Project | Total | Reviewed | Implemented | Remaining |
| --- | ---: | ---: | ---: | ---: |
| Bonfire | 196 | 58 | 0 | 138 |
| BookWyrm | 109 | 6 | 0 | 103 |
| Discourse ActivityPub | 3 | 3 | 1 | 0 |
| Fedify | 499 | 31 | 9 | 468 |
| Gancio | 118 | 38 | 6 | 80 |
| Mastodon | 534 | 534 | 38 | 0 |
| Mbin | 14 | 14 | 3 | 0 |
| NodeBB | 71 | 71 | 0 | 0 |
| Pixelfed | 346 | 91 | 0 | 255 |
| Pleroma | 220 | 220 | 43 | 0 |
| **Total** | **2,110** | **1,066** | **100** | **1,044** |

Non-ActivityPub Discourse remains excluded. Gancio is next with 80 arithmetic commits remaining, followed by BookWyrm (103), Bonfire (138), Pixelfed (255), and Fedify (468).
