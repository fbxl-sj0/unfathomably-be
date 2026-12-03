# Lemmy community vote settings

- Project: Lemmy
- Commit: `f4ad406226c27ed16bcd98c9b6408934c9f00f00`
- Date: 2026-10-20
- Source: https://github.com/LemmyNet/lemmy/commit/f4ad406226c27ed16bcd98c9b6408934c9f00f00
- Disposition: reviewed; retain as a full-feature implementation candidate,
  not a field-only backport.

The commit moves vote policy from instance-wide settings to each community.
It adds separate post/comment upvote/downvote modes (`All`, `Local`,
`Subscribed`, `Disable`), applies community defaults at creation, supports
community edits, serializes the values on ActivityPub Group objects, and
checks votes against actor locality or accepted community membership. Its
rejection path removes an existing vote when a newly attempted vote is no
longer permitted.

Unfathomably's existing group model has a moderator-only posting flag and an
accepted-membership lifecycle, but no persisted per-community vote settings.
The current local interaction path is centered on ActivityPub `Like`; a safe
port must decide how Lemmy `Dislike` maps rather than advertise unsupported
downvote controls. The complete slice therefore requires storage migration,
owner-authorized API create/edit validation, frontend controls, ActivityPub
round-trip behavior, local and incoming vote enforcement, and regression tests
for posts, comments, membership states, disabled votes, and removals.

No source behavior changed for this commit. The project lane remains open; this
review advances one current-head commit and is not counted as a completed lane.
