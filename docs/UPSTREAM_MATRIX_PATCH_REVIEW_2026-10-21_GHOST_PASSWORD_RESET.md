# Ghost current-head review: password reset token binding

- Repository: `TryGhost/Ghost`
- Reviewed commit: `11af3e13fdd310492ec6988585f2ed64be7a54ed`
- Commit date: 2026-10-21 16:55:34 UTC
- Subject: `Updated password resets to use typed security helpers`
- Matrix relevance: account security behavior; the upstream change itself
  primarily migrates a package API and adds regression coverage.

Ghost's new tests preserve links issued by the prior security package while
proving that a password-hash change invalidates them. Unfathomably's reset
records were single-use and time-limited, but were not bound to the password
state at issuance. Redemption also loaded the user through a local cache, which
could be stale after a password update on another active-active node.

Implemented in the BE: store only a SHA-256 digest of the password hash with a
new reset token, lock the token and freshly-read account row in one transaction,
and compare digests in constant time. This also serializes competing redemptions
across active-active nodes. The migration expires already-issued links;
its rollback also retires outstanding links before dropping the binding field,
so rollback cannot reactivate links that were invalidated while upgraded.
Focused regressions cover direct password changes with a stale user cache and
multiple reset links issued for one password state.

No Ghost-specific package or UI code was ported. BE qualification and live
deployment remain pending.

# End of review
