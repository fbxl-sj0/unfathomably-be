# Nostr private-message native comparison and recovery

Checkpoint: native-api-ui-119. Overall matrix goal remains active.

## Native repairs

- Admit a signed gift wrap according to its active local recipient, not its random outer signing key. AUTH is not a general writer credential.
- Accept standard recipient relay hints, expiration and alternative-text tags as bounded metadata, not authority or relay destinations.
- Keep missing/mismatched local keys and identity, persistence or projection failures operational and retryable. Do not expose decrypted content or raw changesets in worker results.
- Retry stored but unmapped envelopes and derive the chat object ID from the verified rumor plus both participants.
- Validation precedes the generic pipeline duplicate guard. If projection fails, recover only an already-committed Create with the identical object ID, sender, sole recipient and ChatMessage type. Unrelated/mismatched rows remain errors.

## Registered kinds and actual native scope

The retained upstream registry patch is `b82211e96c6dad616ed2ea43034c1c621256b745`. Its four additions were compared with the native dispatcher, advertised NIPs and primary protocol contracts.

- Kind10040 is a NIP85 trusted-service-provider preference. Native raw storage does not turn recommendations into verified local counts or moderation authority.
- Kind33534 is a NIP43 relay role definition, not a NIP29 community moderator grant. NIP43 is not advertised.
- Kind38000 is a NIP87 mint recommendation. Native raw relay transport does not fetch mint endpoints, make payments or grant trust.
- Kind21059 is live-only NIP59 envelope transport. The previous recipient-read/live-only boundary remains covered; persistent NIP17 chat projection accepts kind1059, not21059.

A signed raw-ingest regression checks that the three unadvertised registry kinds do not create ActivityPub activities or administrator grants. This is a no-native-overlap disposition, not a claim of full NIP43/85/87 support.

Primary references: [registry](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/README.md), [NIP17](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/17.md), [NIP43](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/43.md), [NIP85](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/85.md), [NIP87](https://github.com/nostr-protocol/nips/blob/b82211e96c6dad616ed2ea43034c1c621256b745/87.md).

## Proof and limits

- Three original-owner behavior assertions fail as intended.
- Final75 tests across eight focused suites pass, including16 new cases. Runtime compilation and test compilation enforce warnings-as-errors; formatting passes.
-70 strict Credo checks on the new test file find no issues. Existing runtime-owner/global strict qualification remains required.
- Six final QA/canonical hashes match independently; the private PostgreSQL process is stopped.
- The existing source, dependencies and build tree were reused. No full backups, build clones, production interactions or deployment were performed.

Foreign-relay AUTH, advertised kind10050 private inbox consent, independent-connection races, historical job recovery, full release qualification and browser soak remain explicit followups. FE runtime is unchanged; both release notes are updated.

<!-- end of UPSTREAM_MATRIX_NOSTR_PRIVATE_RECOVERY_2026-10-06.md -->
