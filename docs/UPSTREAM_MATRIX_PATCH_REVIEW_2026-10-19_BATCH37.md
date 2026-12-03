# Upstream Matrix Patch Review - 2026-10-19 - Batch 37

## Scope

Resolved the previously unavailable Streams security-context diff and compared
it with Unfathomably's current ActivityPub builder and Data Integrity proof
support.

## Streams finding

- Commit `372e6bf16dab499964ddee7948b025c91d4e9c5b` in `streams/streams` adds
  `https://w3id.org/security/data-integrity/v2` alongside the ActivityStreams
  context on manually constructed outgoing `Follow` and `Accept` messages.
- The same Streams implementation signs outgoing activities using the
  `eddsa-jcs-2022` JCS proof suite. Its other generated activities carry the
  corresponding context through the common ActivityStreams context builder;
  these Follow/Accept paths built the envelope manually and had omitted it.
- In Unfathomably, `Pleroma.Web.ActivityPub.Builder` constructs Follow and
  Accept activities, while `Pleroma.Web.ActivityPub.JSONLDContext` provides the
  normal outbound context. `Pleroma.Web.ActivityPub.DataIntegrityProof` is a
  bounded inbound verifier, not an outbound proof signer. Adding only the
  context URL would not create a signed Follow/Accept and would not deliver the
  interoperability behavior this Streams change supports.

## Disposition

No local source change was made. Do not count this as a port or as proof that
Unfathomably sends Data Integrity proofs. Any future outbound proof support
needs its own design for local assertion keys, proof generation, canonicalized
contexts, and peer-side verification. Existing inbound proof verification
remains unchanged.

## Qualification

The source diff and current local code were reviewed. No tests, build, or
deployment were needed because no runtime code changed.

## Upstream reference

- [Streams security context on Follow and Accept](https://codeberg.org/streams/streams/commit/372e6bf16dab499964ddee7948b025c91d4e9c5b)
