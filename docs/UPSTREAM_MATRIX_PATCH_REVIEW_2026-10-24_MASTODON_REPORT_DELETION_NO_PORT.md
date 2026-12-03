# Mastodon current-head review: report evidence during account deletion

Date reviewed: 2026-10-24

## Upstream finding

- Mastodon PR #40650, merged 2026-09-24, changes account deletion to retain deleted-at status rows when reports reference those statuses.
- Official review: https://github.com/mastodon/mastodon/pull/40650
- The upstream change is explicitly partial: it handles future deletions but does not clean up already-orphaned report references.

## Local disposition

No port required. Unfathomably keeps moderation evidence as a report-owned snapshot instead of retaining the status activity row:

- Pleroma.Web.AdminAPI.Report reconstructs private snapshot activities from report-embedded object data.
- Pleroma.Web.AdminAPI.ReportDeletionVisibilityTest exercises status deletion, local actor deletion, and remote actor deletion. It asserts public status/history return not found, the public object is a content-free Tombstone with no formerRepresentations, staff can still see the report snapshot, and anonymous/non-staff callers cannot.
- Snapshot rendering has a dedicated staff-only StatusView path; the ordinary and unauthorized render paths return nil.

This is a more privacy-preserving local equivalent than retaining a deleted status row solely for report lookup. No source or changelog change was made. Tests were inspected but not run in this review.