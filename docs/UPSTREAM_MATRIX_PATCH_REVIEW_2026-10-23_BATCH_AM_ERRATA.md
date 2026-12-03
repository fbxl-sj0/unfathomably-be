# Upstream patch review - Batch AM erratum

Date: 2026-10-23
Scope: Reconcile the NeoDB Batch AM implementation with the canonical BE tree.

## Reconciliation and correction

The five canonical source/test file hashes matched Batch AM's recorded
post-change hashes, so its implementation was already present in
`../unfathomably-be`, not merely retained as a detached patch.

Reviewing that implementation found a federation compatibility defect: the new
indexed-reference check accepted only strings. ActivityStreams permits
multiple `actor` values and object/link representations, so valid arrays and
embedded references could be rejected before storage. See the [ActivityStreams
Vocabulary](https://www.w3.org/TR/activitystreams-vocabulary/) `actor`
definition and its multi-actor example.

`Pleroma.Web.ActivityPub.IndexedId` now accepts text, arrays, and embedded maps
when they are safe JSON and fit the 2,048-byte indexed-value budget. The size
calculation includes separator whitespace emitted by PostgreSQL JSONB. The
storage-boundary test now covers multi-value actors, embedded objects and
links, empty reference arrays, and oversized structured values. The BE
unreleased changelog records the compatibility repair.

## Qualification and deployment status

The focused command
`mix test test/pleroma/web/activity_pub/decoded_storage_boundary_test.exs`
produced no output during two bounded 10-second windows and was interrupted.
It did not yield a pass or a test failure; this Windows host remains an
unusable qualifier for this batch. The source/test/changelog changes are in the
canonical BE tree, but are not qualified or deployed. FE is unchanged.

The three NeoDB commits covered by Batches AM and AN remain analyzed but open:
the two implementation candidates await focused qualification, and the
existing-owner disposition awaits release qualification. The legacy ledger
therefore remains at 1,378 closed of 1,412, with 31 not-yet-reviewed entries.
