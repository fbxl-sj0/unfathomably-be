# Nostr Filter Semantics Patch Review (2026-10-21)

## Reviewed upstream patches

- `nostr-protocol/nips` commit `37db639582d857e12468dcccd99b2c7f1d657da9` clarifies that an empty `ids`, `authors`, `kinds`, or tag filter is unsatisfiable and must not be treated as an omitted attribute.
- `nostr-protocol/nips` commit `0b5532c0355ab27f447e071a93c09cf3a2b4aad5` retains that matching rule and adds a recommendation that clients avoid sending empty lists.

## Disposition

The first patch is a protocol correctness invariant; the second is client guidance. An empty list must remain distinct from an absent filter field, or a narrow subscription can silently become broad. The upstream changes do not require relays to change their matching behavior.

No Unfathomably source change is made in this review. The current audit has already traversed the Nostr implementation and test sources, and this pass does not reopen them to establish whether any generated subscription contains an empty list. A code change without that call-site evidence could either hide events or broaden a subscription unexpectedly. Revisit this candidate on a fresh source-inspection pass by tracing every locally generated Nostr filter and adding cases for empty-versus-absent arrays before changing behavior.

This disposition does not alter any matrix completion count. These two commits are one protocol-documentation behavior, not two independent implementation opportunities.
