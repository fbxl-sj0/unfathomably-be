# WordPress ActivityPub matrix review, 2026-09-28

Project: Unfathomably BE

This pass screened the 105 commits on Automattic/wordpress-activitypub's
`trunk` dated 2026-09-01 through 2026-09-28. It reviewed the patches listed
below for transfer to Unfathomably. It does not claim that every commit in
the period received patch-level review, or that the wider matrix is complete.

| Upstream commit | Finding | Disposition |
| --- | --- | --- |
| [9b7d30880b](https://github.com/Automattic/wordpress-activitypub/commit/9b7d30880b) | An unreadable queued outbox activity must not repeatedly fail dispatch. | Applied the same lifecycle principle to malformed Unfathomably publish jobs and actor Deletes without a signing account. WordPress's date fields are not applicable to our Oban rows. |
| [8ee8595d6a](https://github.com/Automattic/wordpress-activitypub/commit/8ee8595d6a) | An untrusted original-host header could validate a signature intended for another host. | No direct port. Our signature pipeline does not use `X-Original-Host`, and `EnsureHostMatchesPlug` checks the request Host against the configured endpoint after verification. |
| [dd7a6019cb](https://github.com/Automattic/wordpress-activitypub/commit/dd7a6019cb) | Incoming activity IDs must not impersonate another actor host. | Already covered on the incoming federation path by `Federator.perform(:incoming_ap_doc)` origin containment before actor lookup. Custom activities check containment again. |
| [b3c559ff43](https://github.com/Automattic/wordpress-activitypub/commit/b3c559ff43) | Account Move must verify `alsoKnownAs` and reach followers. | Already covered by `ActivityPub.move/3`, including the follower collection audience and refusal when the target lacks the source alias. |
| [9b7d30880b](https://github.com/Automattic/wordpress-activitypub/commit/9b7d30880b) | Inbox reads and event streams must not expose `bto` or `bcc`. | Already covered by recursive `BlindRecipients.omit/1` at our ActivityPub output boundaries. |
| [1f5ebab6c2](https://github.com/Automattic/wordpress-activitypub/commit/1f5ebab6c2) | Owner-only reads require an OAuth read scope. | Already covered by `ActivityPubClientScopesPlug`; insufficient bearer scopes proceed as unauthenticated rather than inheriting owner access. |

The new publisher guard is deliberately limited to jobs that cannot be signed.
It does not alter retry behavior for transport failures, temporary remote
errors, or valid queued activities.
