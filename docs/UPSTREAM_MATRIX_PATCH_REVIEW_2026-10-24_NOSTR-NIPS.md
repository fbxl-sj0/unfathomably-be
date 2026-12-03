# Nostr NIPs current-head review

Reviewed the current `nostr-protocol/nips` head `d47a2ec8aacb9d01ac00e6294ae77582f483ff68` and the recent NIP changes screened in the matrix window.

## Findings

- NIP-01 requires empty filter arrays to match no events. The local relay selector rejects empty `ids`, `authors`, `kinds`, and tag selectors rather than broadening them; existing focused tests cover these cases. No change needed.
- NIP-39 defines kind `10011` for external identity claims. NIP-51 assigns favorite follow sets to kind `10021`; this is not a kind collision. The local kind-`10011` profile-claim path is appropriate, and the Bluesky/Discord claim providers are already implemented. Do not replace kind `10011` with `10021`.
- NIP-92 permits image metadata tags for profile pictures and banners. The local profile image path already emits `imeta` metadata, and its tests cover current images and omission of stale banner URLs. No change needed.
- NIP-CD slash-command support and NIP-86 relay-administration methods are optional capabilities. Unfathomably does not advertise a command executor or NIP-86 interface, so adding partial implementations would create unsupported behavior without a demonstrated user need.
- Recent NIP text-only and heading changes have no runtime transfer.

## Disposition

No source change was justified by this review. The `10011` versus `10021` concern is closed as a false alarm based on the current specifications.

## Primary references

- [NIP-01](https://github.com/nostr-protocol/nips/blob/master/01.md)
- [NIP-39](https://github.com/nostr-protocol/nips/blob/master/39.md)
- [NIP-51](https://github.com/nostr-protocol/nips/blob/master/51.md)
- [NIP-92](https://github.com/nostr-protocol/nips/blob/master/92.md)
- [Reviewed upstream head](https://github.com/nostr-protocol/nips/commit/d47a2ec8aacb9d01ac00e6294ae77582f483ff68)
