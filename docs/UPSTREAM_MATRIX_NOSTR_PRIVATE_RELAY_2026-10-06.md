# Native Nostr relay privacy comparison

Checkpoint: `native-api-ui-118`. The overall matrix audit remains incomplete.

## Native contracts

The retained event-registry change `b82211e96c6dad616ed2ea43034c1c621256b745`
adds kind 21059 alongside other kinds. Its registry row remains open because
registering a number does not establish a complete native workflow.

The comparison used the immutable NIP-42, NIP-29, and NIP-59 texts at that
revision. NIP-42 authenticates keys on a particular relay connection. NIP-29
distinguishes private message access from hidden metadata. NIP-59 distinguishes
persistent gift wraps from ephemeral real-time envelopes.

## Source changes

- Each socket receives a cryptographically unpredictable 256-bit challenge.
- Signed kind 22242 AUTH proofs require one matching challenge and relay URL,
  with a ten-minute timestamp window. Scheme, host, port, and path are checked;
  userinfo, query, and fragment tricks are rejected.
- Up to sixteen authenticated keys are retained together. Additional keys are
  explicitly rejected rather than replacing a previously authenticated key.
- Authentication alone creates no identity, membership, or publishing authority.
- History, COUNT, and live delivery use the same recipient/group read boundary.
  Broad anonymous subscriptions retain public content, but not ciphertext.
- SQL excludes unauthorized private candidates before the history candidate cap.
  Exact tag and group checks run before the result limit and COUNT response.
- Legacy kind 4 messages admit their sender or recipient. Gift wraps admit only
  their authenticated recipient, not the random outer signing key.
- Local private group reads require active local membership. Remote private
  group reads use the existing verified member/administrator directory, not an
  ActivityPub follow as an implicit permission grant.
- Public groups remain public. Private-but-not-hidden group metadata remains
  discoverable. Hidden metadata requires membership.
- Trusted cluster messages preserve the originating relay for group reads.
  An old group message without usable stored provenance fails closed instead
  of borrowing a same-named group from the local relay.
- Authentication proofs never enter ordinary EVENT ingestion, storage, or hub
  broadcasts. Bare seals and rumors are not exposed through history or live reads.
- Valid kind 21059 envelopes can retain bounded routing metadata. They remain
  ephemeral, and the NIP-17 offline-chat importer accepts only kind 1059.
- REQ and COUNT share the existing bounded per-connection work budget. A rejected
  replacement subscription is removed rather than silently remaining active.

The privacy defect concerned encrypted envelopes and recipient metadata. The
audit did not demonstrate disclosure of decrypted message plaintext.

## Executable evidence

The original-owner control retained the new pure helpers and test suite, then
ran three existing-API assertions. All three failed at their intended behavior
boundaries: anonymous stored ciphertext, anonymous live gift wraps, and hub
broadcast of an authentication proof.

The patched seven-suite run passes 59 tests, including 21 new regression cases.
Formatting and warnings-as-errors compilation pass. All 70 configured strict
checks pass on the three new files; this is not an existing-owner-wide or global
lint claim. Ten final canonical/QA owner hashes independently match, and the
isolated PostgreSQL process is stopped.

The first control run had a missing factory import. Its setup also assumed an
AUTH challenge existed in the original code. These harness errors were corrected
before accepting the negative-control proof. The first green run passed all 59
tests but reported one strict nonce-helper style issue, subsequently corrected.

## Remaining work

This batch does not close the other registry-kind comparisons, full relay wire
qualification, or the complete private-message workflow. In particular, random
outer-key private-envelope ingress still needs comparison with the existing
writer/recipient approval boundary. Operational private-message projection
errors and durable community metadata publication are separate retained signals.

Full BE/FE lint, matrix, dependency/vendor-security, HA migration/cache gates,
deployment, and authenticated/anonymous browser/backend soak remain pending.
The FE needs no runtime change for this backend relay boundary. No production
posts, follows, reactions, accounts, tokens, or notifications were generated.

One existing source/dependency/build tree and private database were reused. No
full backup or duplicate build tree was created. Only compact proof artifacts
and owned temporary staging are involved.

<!-- end of UPSTREAM_MATRIX_NOSTR_PRIVATE_RELAY_2026-10-06.md -->
