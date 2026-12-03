# Nostr private-outbox workflow repairs

Checkpoint: native-api-ui-120. Overall matrix goal remains active and incomplete.

## Source improvements

- Treat an advertised kind10050 inbox list as consent for private delivery. Missing, empty, malformed or policy-disallowed lists cannot be reconstructed from public profile/discovery relays.
- Fail readiness validation before creating a misleading chat when no available private inbox is advertised. Preserve normal ActivityPub recipients and trusted native imports.
- Default an omitted nostr_ingest option safely; only explicit true bypasses the outbound native check. The former strict not-nil expression could raise on ordinary requests.
- Return a stable operational error when inbox metadata cannot be persisted, retaining ingest-worker retry rather than silently losing preferences.
- Preserve signed events locally, require durable relay delivery enqueueing and only then announce locally. Queue failures reach callers instead of being acknowledged as sent.

## Evidence and limits

- Five corrected original-owner controls fail independently at the intended behavior assertions.
- Final88 tests across nine focused suites pass, including13 new cases. Formatting, runtime warnings-as-errors and test warnings-as-errors pass.
-70 strict Credo checks on the new test file find no issues. Existing-owner/global strict qualification remains pending.
- Three final canonical/QA hashes match independently; private PostgreSQL is stopped.
- No new commit rows are counted in this follow-through batch. Four source findings are staged; this does not close the retained registry row or the entire audit.
- Source/deps/build directories were reused; no full backups, build clones, production interactions or deployment occurred. FE runtime is unchanged and both release notes are updated.

## Primary protocol comparison

[NIP17 at the retained revision](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/17.md) restricts recipient delivery to advertised kind10050 inboxes and treats absence as unreadiness. Public relay reachability is not consent.

[NIP42 at that revision](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/42.md) permits multiple authenticated public keys per connection and requires relays to recognize them. Subscription retry must follow the corresponding authenticated acknowledgement, not infer authority from a challenge or unrestricted public connection.

## Retained native work

The unchanged RelayConnection callback still only logs AUTH challenges. Safe recipient-bound foreign read authentication, challenge replacement/disconnect cleanup, acknowledgement correlation and bounded auth-required subscription replay remain necessary. Captured source: native-120-owner-index.json. Do not infer success from existing server-side AUTH support.

The existing per-relay publish worker delegates to RelayDelivery. Review that actual transport and partial/private delivery failures before claiming full remote interoperability. Do not automatically reveal a private-message sender's personal identity to a relay write-authentication challenge. Historical recovery, independent SQL races, the existing109 community metadata publication signal, consolidated release gates and browser soak remain retained.

<!-- end of UPSTREAM_MATRIX_NOSTR_PRIVATE_OUTBOX_2026-10-06.md -->
