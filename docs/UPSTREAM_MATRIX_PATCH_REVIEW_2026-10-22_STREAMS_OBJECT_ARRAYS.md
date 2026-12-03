# Streams matrix head review: 2026-10-22

Reviewed matrix head: `d7cf0472b7fef9052600d6f20ed8822c2dc51735`.

The patch makes the ActivityStreams verb mapper tolerate an array and makes
the object mapper select the first item when the `object` value is an array.
Unfathomably already has regression coverage for array-valued activity types.
The targeted ActivityPub test search found no direct object-array fixture.

The object-array change is not safe to copy as a blanket normalization rule:
selecting the first value can silently discard additional objects in a
multi-valued activity. No concrete accepted activity shape was identified in
this review that requires first-item semantics. Keep the existing behavior
until a supported verb and its expected multi-value semantics can be pinned
down with a wire fixture and regression test.

Disposition: reviewed; no implementation change warranted from this commit.
