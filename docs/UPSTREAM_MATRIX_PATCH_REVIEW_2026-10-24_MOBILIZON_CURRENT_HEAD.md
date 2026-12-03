# Mobilizon current-head review - 2026-10-24

## Current ref

Official repository: https://framagit.org/kaihuri/mobilizon
Observed head: `f2590486f6ee056f01fa05412a16f9a08c65357e` (2026-09-30,
release preparation).

## Behavior review

- `d2688d53012af4938f4b8f73734729b6918c2d9d` made event-picture updates
  presence-aware and required the media UUID to belong to the event organizer.
  The presence rule is directly useful for partial event editing. The local
  native event API already has field-presence and banner-owner tests, but did
  not explicitly prove that omitting `banner_id` preserves an existing banner.
  Added that regression case to `event_partial_update_test.exs`.
- `949544f3b1aabb4b9906d45e933a12d28fc2d570` later removed the actor ownership
  condition from picture lookup. That relaxation is not copied: local event
  creation/editing explicitly rejects republishing another account's uploaded
  banner, and the test remains an important security boundary.
- `ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4` drops obsolete Todo tables without
  removing `todos_url` from actors after removing the schema field broke
  federation. Unfathomably has no matching Todo actor surface to preserve.

The new partial-banner regression has not been run. No BE runtime source, FE,
or live node changed. The BE changelog records the added coverage. Existing
Mobilizon media-timeout and timezone rows were dispositioned separately and
were not repeated here.

This is a scoped review of the current ref and the relevant event/media commits,
not an exhaustive Mobilizon history review. Its original provisional 40/53
count is stale; the latest joined checkpoint from the continuing audit is
47/53. The CSV was not re-read or edited in this follow-up.

## Follow-up: tolerant handling of foreign Event extensions

Mobilizon issue #1669 reports that incoming Events from Gancio and WordPress
can be rejected when the receiver encounters data it does not understand, with
an `Image` attachment given as an example. The issue points to FEP-8a8e and the
principle of processing understood fields rather than rejecting the whole
object. This is a concrete interoperability candidate, not evidence that
Unfathomably has the same defect.

The previously reviewed Unfathomably change concerns presence-aware updates to
locally owned event banners; it does not qualify permissive parsing of remote
Event payloads. A source trace now confirms that the separate incoming Event
path already handles this case: `EventValidator.fix_event_attachments/1`
retains only attachments accepted by `AttachmentValidator`, while its explicit
schema cast ignores unknown extension fields. The core Event validator still
checks actor, host, attribution, audience, required identifiers, and event
times. `event_external_validation_test.exs` covers retaining a valid Image,
discarding an unsupported Service and malformed attachment, and accepting an
unknown future Event property in the same payload.

Disposition: `already_handled_locally`; no duplicate parser change is
warranted. The focused test was inspected but not run in this continuation.

The referenced Mobilizon commit page was not accessible during this review, so
the issue description and linked FEP remain the evidence for the upstream
candidate; no patch-level claim is made about that commit.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_MOBILIZON_CURRENT_HEAD.md -->
