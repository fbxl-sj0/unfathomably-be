# Upstream matrix patch review: Mobilizon

Date: 2026-10-19

## Progress accounting

- Refreshed source heads: 28 of 52 behavior lanes; 24 remain.
- The official development documentation currently points to
  [`kaihuri/mobilizon`](https://framagit.org/kaihuri/mobilizon). Its current
  `main` head observed for this review is
  [`f2590486f6ee056f01fa05412a16f9a08c65357e`](https://framagit.org/kaihuri/mobilizon/-/commit/f2590486f6ee056f01fa05412a16f9a08c65357e),
  dated 2026-09-30 (“prepare for release”).
- The latest 100 source-history entries were screened for event and federation
  work. Five relevant patches below received focused diff review; this is not a
  full review of all 100 patches.

## Patch findings

- [`1bf5107a027066fddb4117c60fd5850c643ae2fb`](https://framagit.org/kaihuri/mobilizon/-/commit/1bf5107a027066fddb4117c60fd5850c643ae2fb)
  does not change federation runtime behavior. It pins `tz_world` after a
  regression and replaces stale remote avatar/header URLs with null in a test
  fixture. The commit message mentions a timeout when media does not exist;
  the reviewed diff is test/dependency cleanup, not a general missing-media
  recovery fix.
- [`ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4`](https://framagit.org/kaihuri/mobilizon/-/commit/ff6cf4a0c0e390e99b1c66470f10ae44d2624dc4)
  keeps the `todos_url` actor field while removing old todo tables. Removing
  that serialized field had broken federation for peers that still consume it.
  This is a compatibility lesson against deleting actor properties merely
  because the local feature was retired.
- [`ac4f2357d097113d2fc4a392853d28b7810a36e5`](https://framagit.org/kaihuri/mobilizon/-/commit/ac4f2357d097113d2fc4a392853d28b7810a36e5)
  suppresses federation of draft and non-public `Article` objects, including
  link-accessible or member-only posts. The check is applied both when the
  post activity is constructed and in the outbound federation path.
- [`5b54103651505895e40187e4bec628eba11a559d`](https://framagit.org/kaihuri/mobilizon/-/commit/5b54103651505895e40187e4bec628eba11a559d)
  builds an `Announce` using the announcing actor's `to` and `cc` recipients,
  rather than copying the announced object's audience.
- [`6c5a58206d857b9cfa3d71871c7028bba6a1086a`](https://framagit.org/kaihuri/mobilizon/-/commit/6c5a58206d857b9cfa3d71871c7028bba6a1086a)
  checks that the editing actor is currently a member of the event's organizer
  group and separately validates a changed organizer group before updating the
  event.

## Local comparison and disposition

These changes define useful regression targets for Unfathomably's event and
group paths, but this pass did not establish a matching defect in our source:

- Confirm that link-only, member-only, and draft objects cannot enter public
  ActivityPub delivery merely because they have a public-looking URL.
- Confirm that group `Announce` recipients derive from the group actor's
  authorized audience and do not leak the original object's audience.
- Confirm that group event edits re-check the actor's current organizer-group
  authorization, including attempts to move the event to another group.
- Treat a missing remote image as a media failure, not as a reason for the
  event or its ActivityPub activity to fail. The reviewed Mobilizon commit
  changed a fixture; it did not demonstrate a runtime repair to copy.

No source or changelog change was made. The relevant fixes depend on Mobilizon's
event and group model, so porting code without a confirmed local failing path
would be speculative.

## Next checks

1. Compare the three visibility/audience/organizer invariants against the
   existing Unfathomably event and group pipelines.
2. Add tests only for a confirmed uncovered branch, preserving valid
   follower-only and group-audience delivery.
3. Continue with the remaining 24 source-head refreshes while tracking patch
   screening and local fixes separately.

Primary project references: [Mobilizon development repository](https://docs.mobilizon.org/4.%20Contribute/development/)
and [the current source repository](https://framagit.org/kaihuri/mobilizon).
