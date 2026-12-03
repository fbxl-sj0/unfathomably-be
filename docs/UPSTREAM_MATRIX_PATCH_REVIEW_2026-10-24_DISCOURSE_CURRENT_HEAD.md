# Discourse current-head review

Review date: 2026-10-24

## Reviewed window

Official source: [Discourse repository](https://github.com/discourse/discourse)
and [GitHub commits API](https://api.github.com/repos/discourse/discourse/commits?per_page=15).

Current head in the retrieved window: `eafa0d1225af9f7a1f1d077a807d055c86ce8b9d`
(2026-10-23 22:06 UTC). The latest 15 commits were screened; security and
permission-related diffs were examined directly.

1. `eafa0d1225af` UX: Hide empty notification filters in the user menu.
2. `751546fa1fe0` FIX: Account for child margins when cloaking posts.
3. `1b35da47e411` FIX: Separate RSpec runtime caches per test target.
4. `c6e1e8fdbc40` FIX: Reject API-key access to AI MCP OAuth start/callback.
5. `ceae9f3694b7` FIX: Restrict public chat channel polymorphic type filters.
6. `2229ff84a7dd` FIX: Apply tag visibility and Guardian checks to an AI tool.
7. `b9d2b1b15992` UX: Limit count display in combined AI search tabs.
8. `5fa2ad99946c` FIX: Respect silence/closed/archived state when editing
   Post Voting comments.
9. `167479b1fa54` FEATURE: Add a direct-mentions tab to the user menu.
10. `97a5569ac79d` FEATURE: Add oneboxes for live-room links.
11. `7a5682410c25` SECURITY: Escape lazy-video provider titles in chat.
12. `c1b8ed595344` PERF: Trim candidate metadata sent to Ask AI.
13. `b240fc9c81c8` FEATURE: Search custom tools as Ask AI sources.
14. `6f7a16d338d2` SECURITY: Correctly invoke the staff-action context HTML
    allowlist predicate.
15. `3c0dab41c615` DEV: Bump the development version.

## Local disposition

- The chat channel vulnerability depends on accepting a caller-provided model
  class name. No equivalent user-controlled `constantize` path was found in the
  Unfathomably web API search; no patch was selected.
- The staff-action-log fix addresses a trusted-HTML branch in Discourse's
  Ember template. Unfathomably's moderation-log view does not inject context as
  raw HTML; React renders it as text. No port was selected.
- The direct-mentions tab and AI tooling are product-specific surfaces absent
  from this FE/BE.
- Post Voting's author edit guard uses the parent topic's closed/archived and
  author-silenced state, with a staff override. Unfathomably already blocks new
  replies below locked ActivityPub objects. Its analogous edit policy for an
  existing reply in a remote locked thread was not established in this pass;
  keep that narrow behavior open rather than generalizing the plugin rule.
- Other commits in this window concern Discourse-only layout, tests, or
  onebox/AI behavior and did not identify a compatible product change.

This is a screened current-head window, not a claim that the wider Discourse
history or the full 52-lane matrix is complete. No runtime code, changelog, FE,
dependency, or deployment changes resulted.

## Locked-thread edit follow-up

A targeted local check found the lock rejection in `Pleroma.Web.CommonAPI.ActivityDraft` on reply creation; the checked status-update path has no corresponding `comments_enabled` guard. This does not establish a defect to port from Discourse: its change is for the Post Voting plugin's own comment policy, while ActivityPub `commentsEnabled`/Lock has been treated locally as preventing new replies. Preventing an author from correcting an already-existing reply would be a broader policy change with no interoperability evidence in this commit. Disposition: close as non-actionable for this upstream patch; do not add an edit prohibition. This is a scoped API-path check, not a claim about every inbound remote Update path.
