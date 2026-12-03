# Upstream Matrix Patch Review, 2026-10-21, Platform Batch 2

This is a scoped current-head review receipt. It does not close matrix lanes or
claim that every commit in these repositories has been audited.

## Current refs observed

- Manyfold: `16887d2bc5c0a6eabe43aeaa17cc7a879f54b197` (2026-10-21). The tip is dependency maintenance. Its Alpine CA package floor is distribution-specific and is not a safe generic Dockerfile transplant.
- Bonfire: `83910578d155566bd6f57689cbe4c0bd0b29ae9b` (2026-10-21). The reviewed `8f4159527f57224388cf981f0ea25678bc5cdffe` app commit documents `EMAIL_LINK_GRACE_SECONDS=300`, but does not implement the token behavior. Trace the owning component before considering a port.
- Forgejo: `15a11ee292579645fa94a8b8ac80c382da416e89` (2026-10-21). Reviewed this performance change and `1004f488c2849555dd5bce7007b32979e36e6043` for replies to pull-request review threads.
- Mobilizon: `f2590486f6ee056f01fa05412a16f9a08c65357e` (2026-09-30). Inspected `b00757c22341e829270de39673cc4df52e7b1c20`, `1bf5107a027066fddb4117c60fd5850c643ae2fb`, and `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4`.
- Ghost: `c6cebcd2221e7492c5c84aa1c90411a421977118` (2026-10-21). Reviewed password-reset helper update `11af3e13fdd310492ec6988585f2ed64be7a54ed`.
- WordPress ActivityPub: `2a33276649075281711ba992a3d1990952fa0555` (2026-10-21), theme-aware reaction-count styling.
- Fedify: `756933d07ed00530bfadf73e176563dcdeb4a7ed` (2026-10-17). Inspected `ae36326a317b3782fcc80497610dadcbecab9ffe`, `ec55aa2215644961b8411faca3d0ffe221e362ed`, and `110e47e406593099013609dc88aeb0d26fe2347a`.
- Wanderer: `298d3369354862d96bd1f769880a047ca90e2b2e` (2026-10-17). Reviewed attachment-wire change `0f29311ce049079284965f72432aaf3b25ff08b7`.
- Flohmarkt: `87ac2c47de3eb2152b48bad1cb87e8b259c3d446` (2026-09-10), keeping an empty tag-cloud container mounted so client-side tag additions have a target.
- NeoDB: `7c834971285b2cd243ae68ef6ccda018e267289b` (2026-10-20). Also inspected malformed-cursor fix `46d9c4251f98cd04ccf616518190903d54bcae9f`.
- Takahē: current GitHub tip remains `d45f22c9c2f5e4feec9f9692c36b8385d51ec981` (2024-08-28); no newer commits were present in the branch response.

## Portability dispositions

- Wanderer's ActivityPub attachment correction is already covered on our inbound path. `ArticleNotePageValidator` normalizes a bare attachment object before the `embeds_many` cast, and its regression tests include a single-object attachment. The validator also handles compact single-object URL values and URL arrays. No duplicate fix was added.
- Fedify's WebFinger JSON-array rejection is already covered by our map-only `Jason.decode/1` match and tests for array and null descriptors. Fedify's linked-context and queue-replayability protections have no direct counterpart: our reviewed inbox path processes the authenticated parsed body without re-expanding remote JSON-LD contexts.
- Ghost's password-reset token compatibility test has an equivalent, stronger BE invariant: reset tokens are one-use, bound to a digest of the current password hash, compared with constant-time comparison, and redeemed while locking both token and user rows in one transaction. No change was needed.
- Forgejo reports a 93% reduction on its 237-tag page by reusing repository state and batching Git object lookups. This is a useful N+1/batched-I/O pattern, but there is no Forgejo tag lookup in our BE; no generic rewrite was justified from that result alone. Its review-thread reply route is Forgejo API behavior, not an ActivityPub wire operation.
- Mobilizon's five retries with three-second delays and longer media timeouts could amplify latency and remote load if copied into request-path media fetches. Keep this as a candidate for a background-only, bounded retry comparison, not a direct port. The `todos_url` migration revert is a compatibility reminder, not a field we implement.
- NeoDB's recommendations source filter and custom page-size accounting are internal catalogue API behaviors. Its malformed `last` timestamp guard is sensible, but our public post timelines use ID/keyset cursors; no direct endpoint match was established in this batch.
- Flohmarkt's persistent empty tag-cloud container is a client-rendering workflow pattern. Local FE parity was not established here, so it remains an FE candidate rather than a claimed fix.
- Manyfold's CA package floor and WordPress's reaction-count link styling are respectively Alpine-specific deployment work and block-theme styling. Neither was copied into the BE/FE.
- Bonfire's email-link grace setting is a useful candidate, but the inspected app commit only documents it. Do not emulate its semantics until the token owner, replay window, and one-time action behavior are traced.

No product source, changelog, test, build, or deployment change was made in this batch. These SHAs have not been joined to the exact predecessor-head reconciliation set, so the open-head and historical-row counts remain unchanged.

## Next

Continue refreshing and reviewing the remaining matrix heads. Start with the
current `snac2` and Streams refs, then reconcile every reviewed SHA against the
canonical head/patch-receipt index before changing any coverage numerator.
