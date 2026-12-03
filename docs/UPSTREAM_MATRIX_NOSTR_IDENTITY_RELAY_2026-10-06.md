<!--
Project: Unfathomably peer matrix review
File: UPSTREAM_MATRIX_NOSTR_IDENTITY_RELAY_2026-10-06.md
Purpose: Record native Nostr identity and relay-management comparisons.
Responsibilities: Separate implemented profile behavior from unsupported RPCs.
This file does not certify release qualification, deployment or all NIP support.
-->

# Nostr identity and relay comparisons

## Identity proof presentation

Reviewed NIPs commit `0046368a747c5c25ae2bec28bae0e537744c8f10` against
the signed kind10011 importer, profile metadata and ordinary account fields.
The original importer recognized only GitHub, Twitter, Mastodon and Telegram.
Bluesky and Discord claims were discarded.

The native importer now recognizes all six providers. A dedicated parser bounds
claims, rejects control characters and preserves complete identifiers instead
of truncating them into different identities. Case-insensitive identities are
normalized before duplicate removal. Extra tag parameters remain compatible.

Provider-specific proof links reject credentials, fragments, query overrides
and path traversal. Unsafe link shapes remain escaped profile text. Every
claim field retains `verified_at: nil`. No proof is fetched automatically, no
account is merged, and no authentication or moderation authority is granted.
Replacement claim events remove old fields without creating timeline entries
or notifications. Existing frontend profile-field rendering consumes the links.

The [reviewed NIP-39 revision](https://github.com/nostr-protocol/nips/blob/0046368a747c5c25ae2bec28bae0e537744c8f10/39.md)
also clarifies proof wording and restricted Discord message access. This batch
does not claim automatic external ownership verification.

## Relay administration comparison

Fully reviewed primary patches:

- `5b9920982ae1f4061328c1b09a90360da28d13c8`: event unallow/unban and list methods.
- `182a13e3be61e0e11edd1ecd5f1fa176e0aadab8`: method permissions and independent allow/ban semantics.
- `62d5feddb1a12f4d454af3890af5253e7292f1d2`: NIP-43 invite claim management through NIP-86.

Native contracts inspected: `Nostr.supported_nips/0`, `NostrRelayPlug`,
`RelaySocket` and the report moderation boundary. NIP-43 and NIP-86 are not
advertised. Non-GET relay requests return 405; unsupported WebSocket messages
return NOTICE. Reports can create locally actionable moderation records but
cannot automatically ban or allow their targets. There is no native NIP-86
allow/ban or invitation RPC state to migrate. These are confirmed non-overlap
comparisons, not newly implemented relay features or verified remote RPCs.

The event registry addition `b82211e96c6dad616ed2ea43034c1c621256b745` was read,
but its native semantic assessment remains open, especially ephemeral gift
wrap behavior. A documentation registry entry does not prove native support.

## Scoped qualification and resources

An isolated PostgreSQL/network namespace reused the existing QA source,
dependencies and build tree. No production accounts, posts, follows, messages
or tokens were created.

- Original Identity owner with the new pure helper: 48/49 tests passed.
- Its sole failure proves loss of the new providers during signed event import.
- Updated owners: 49/49 tests passed across six focused suites.
- New parser and regression suite: 70 configured strict checks, zero issues.
- All three changed owners: formatting and warnings-as-errors compile passed.
- Existing Identity-wide lint, full matrix, HA deployment and browser soak remain release gates.

The first QA attempt stopped before source mutation or tests because its guard
used a pre-format `SHA256` instead of the saved `CurrentSHA256`. Canonical and
QA User hashes matched directly. The corrected guard also checks retained Text
against the selected current checksum; this harness correction is not counted
as a product defect. Immutable failed-attempt evidence is retained.

<!-- end of UPSTREAM_MATRIX_NOSTR_IDENTITY_RELAY_2026-10-06.md -->
