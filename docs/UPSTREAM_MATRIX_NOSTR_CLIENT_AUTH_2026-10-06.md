# Foreign private-relay authentication

Checkpoint: native-api-ui-121. Overall matrix goal remains active and incomplete.

## Native repair

The previous client callback logged AUTH challenges and acknowledged CLOSED as terminal without authenticating private readers. A connected socket was therefore not proof of inbox compatibility.

Only a known private subscription for kinds1059/21059 and eligible active local recipients can request authentication. The actual approved relay URI and bounded challenge enter a signed kind22242 proof. Challenges alone cannot select or authenticate an actor. Public or mixed-kind queries, unknown subscriptions, remote accounts and policy refusals do not acquire credentials.

Matching acknowledgements permit one replay per subscription/challenge after all required recipients authenticate. Multiple public keys share one connection as required by the protocol. Repeated closures retain the original deadline; rejected proofs are not signing loops. Challenge rotation invalidates stale proofs and acknowledgements. Changed/closed subscriptions prune abandoned pending proofs; later legitimate requests can authenticate again. Recipient policy is checked before sending queued proofs and replay frames. Requests, key counts, challenge rotation and wait time are bounded. Connection resets discard authentication state.

AUTH proofs are transport credentials, not stored social events or authority to write, administer relays or join groups. Personal message senders are not authenticated automatically to satisfy a relay write policy.

## Primary comparison

[NIP42 at the retained revision](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/42.md) specifies challenge-bound authentication, matching OK responses, multiple authenticated keys and subscription replay. [NIP17](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/17.md) provides the private-inbox context. No new commit rows are counted for this follow-through implementation.

## Executable evidence and limits

- Three original callback controls fail independently at challenge retention, proof emission and one-shot filter retention assertions.
- Final118 tests across11 focused suites pass, including26 new cases. A real loopback WebSocket carries AUTH, matching OK, replayed REQ, inbox EVENT, EOSE and CLOSE. Its small fixture envelope proves transport delivery, not encrypted-message decryption or third-party private-client compatibility.
- Runtime/test warnings-as-errors, formatting and70 strict checks on the new helper/test pass. Full existing-owner/global strict qualification remains pending.
- Three canonical/QA hashes match independently; private PostgreSQL is stopped. Existing sources/dependencies/builds are reused. No production posts, accounts, messages, data writes, deployment or full backups are involved.
- FE runtime is unchanged and both release notes are updated. Consolidated tests/dependency/vendor/security gates, retained matrix comparisons, HA deployment and browser soak are still required.

<!-- end of UPSTREAM_MATRIX_NOSTR_CLIENT_AUTH_2026-10-06.md -->
