# Upstream matrix patch review: Owncast

Date: 2026-10-19

## Progress accounting

- Refreshed source heads: 27 of 52 behavior lanes; 25 remain.
- Current `owncast/owncast` head observed: `68fac96cf70cbb45d472de1e242e3fb063c657da`
  (2026-10-18), a security-labeled `kin-openapi` dependency update.
- The relevant federation change in the 2026 history is commit
  [`e26d7fad79b4502391fbca5af391f99c0d878bb4`](https://github.com/owncast/owncast/commit/e26d7fad79b4502391fbca5af391f99c0d878bb4),
  “bind keys to owner host.” Recent featured-stream commits primarily cover
  Owncast-specific stream discovery, ranking, and presentation.

## Patch finding

Owncast now rejects an inbound signed request when the fetched public key's
`keyId` host does not match the host in the key's declared owner actor URI. Its
regression test models an attacker-controlled key document claiming to be a
victim actor. The change is a useful defense against accepting a key that is
not authoritative for the claimed actor.

## Local comparison and disposition

Unfathomably already has private-address restrictions for remote key-document
and HTTP-pool paths, plus signature-document authority handling for separate
key documents. The currently available local evidence establishes the private
URL guard, but does not establish whether a public key document on one host can
claim an actor owner on another host and still authenticate a request.

This is not a confirmed Unfathomably vulnerability. The exact check must be
compared with our multi-key and separate-key-document behavior before changing
it. Any strengthening should bind a key to its declared actor without
incorrectly rejecting legitimate keys hosted on the actor's own origin or
valid actor metadata that uses multiple key documents.

No code or changelog entry was made. The Owncast ActivityPub source continues
to provide an efficient regression-test pattern for this boundary; its
live-stream recommendation and presentation work is not directly portable to
Unfathomably's source-actor model.

## Next check

Add or confirm an inbound-signature test where a key document hosted by
`attacker.example` declares an owner at `victim.example`, while preserving the
existing valid separate-key-document cases. Check the same authority rule for
RSA and supported Ed25519/multikey resolution paths before deciding whether a
source fix is needed.
