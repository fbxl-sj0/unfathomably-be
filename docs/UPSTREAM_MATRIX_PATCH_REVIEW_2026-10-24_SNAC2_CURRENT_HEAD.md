# snac2 current-head review - 2026-10-24

Snapshot candidate: [grunfink/snac2 head 9dfdbe0c0afce61dc96d224265516640e9e510d7](https://codeberg.org/grunfink/snac2/commit/9dfdbe0c0afce61dc96d224265516640e9e510d7), dated 2026-10-22. The head commit updates release notes; the behavior review covered the adjacent 2026-10-21 and 2026-10-22 commits returned by the official repository history.

## Findings and local comparison

- `a00a2b19a76fba937594f67adf027be2bf95f7ff` makes snac2's C chunked-transfer parser track payload length explicitly and stop on empty reads. Unfathomably delegates HTTP framing to Cowboy/Plug and has no equivalent custom C parser to patch.
- `04d7f8244b25b08418166274b51ad5c4dc78be44` removes OAuth tokens and applications after more than one year of file inactivity. Local `Pleroma.Web.OAuth.Token` records `valid_until` and normal insertion/update timestamps, but no reliable last-use timestamp. Deleting by `inserted_at` would revoke potentially active credentials, so no inactivity purge was added.
- Existing local maintenance is already bounded: `LocalStateCleanupWorker` deletes expired tokens and expired/old-used authorizations; token creation enforces the configured lifespan; active user tokens are capped; unowned orphan applications are removed. This covers safe lifecycle conditions without guessing inactivity.
- `9850b0253e26300ff61252708f5e2c750bc5a965` and `412c8164fcabfe60f72c7c79d139e6e33fe12692` avoid creating tokens for an invalid account and delete the associated unusable app. Local token issuance validates current account state while holding the user row lock and wraps authorization exchange and token creation in a transaction; no equivalent orphan-token path was found.
- `c94d5be58d3df7d003692c8b3393cba7ff1cb643` and `e964c6bb7876f712a425c483e5e2621a5622a5ae` evolve which client/request metadata snac2 stores and returns. No analogous request-IP field exists on the local OAuth token schema, so there is no corresponding token-response leak to patch from this evidence.
- `e24609e1f68247b7a5bf787852bd04eaf2bbff65` stores `X-Forwarded-For` when the direct address is absent. This is proxy-trust-specific and would be unsafe to transplant without matching the application's trusted-proxy boundary.
- snac2 added then removed its PeerTube video attachment special case (`a15da19c...` then `b987757e...`) because the change was worse. The removed behavior is not a candidate for porting.
- The quoted-post `RE:` whitespace change and optional Mastodon API-disable switch are specific to snac2's text parser and endpoint architecture; no local defect was established.

## Disposition

No direct source change is justified. The inactivity cleanup lesson is not safe without a real last-use signal and a deliberate credential-expiration policy. This is a supplemental review; the exact row-to-SHA join against the selected CSV is not reconciled, so it is excluded from the provisional 40/53 count.

No source, changelog, test, build, deployment, or CSV disposition was changed.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_SNAC2_CURRENT_HEAD.md -->
## Frozen-corpus count reconciliation

The `40/53` wording above is stale. The latest exact joined checkpoint in the canonical CSV review is `47/53`; this supplemental current-head note remains outside that count because its commit was not joined to the frozen CSV. The CSV was not reopened or changed in this pass.
