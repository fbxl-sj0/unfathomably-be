# September 28, 2026 matrix follow-up: quote and feed behavior

This note records reviewed peer changes without treating a commit-title scan as a completed platform audit.

| Peer commit | Finding | Local disposition |
| --- | --- | --- |
| WordPress ActivityPub `4f8babf2bf29` | The editor distinguishes a quote needing author approval from an ordinary quote. | FE composer now explains manual approval when the BE advertises the target's `quote_approval_policy` as `manual`. Existing BE quote requests, author decision controls, and policy enforcement remain unchanged. |
| NodeBB `03e0e4495b0e` and `6c82eec27b25` | Upload cleanup must not treat image-resize suffixes as part of the stored path. | NodeBB-specific `/assets/uploads/files/` parsing; no corresponding Unfathomably path parser was changed. |
| NodeBB `2cd36780b8fd` | Its legacy object-table conversion needs indices created at conversion time. | NodeBB-specific migration path; no corresponding Unfathomably table conversion. |
| Pixelfed `710bdb899a3f` | Anonymous reblog rendering must not embed a nonpublic original. | Retained for a separate privacy-path review; not claimed as covered by the home-timeline block filter. |
| Pixelfed `29ec0e873908` | A boosted original author's block must be checked as well as the sharer's. | Already present in Unfathomably's REST activity query and websocket streamer. |
| Pixelfed `dba24e9caf` and `6fe0e1c570` | Bulk relationship deletion can leave stale authorization caches. | Follow/unfollow paths invalidate the following and user caches per relationship; remote account deletion paths still merit a separate audit. |

The 53-platform matrix review remains open. This note is not a completion claim for WordPress, NodeBB, or Pixelfed.

Forgejo's September issue-dashboard filtering change (`7730a8061955`) prompted a separate local capability audit. The Forgejo repository API advertises `has_issues`, but Unfathomably's search result discarded it. BE and FE now carry the capability through so a repository with issues disabled is not shown with a misleading issue count or Issues action. This does not imply all Forgejo repositories publish ForgeFed actors.
