# Lemmy per-community vote settings review

## Upstream patch

- Repository: `LemmyNet/lemmy`
- Commit: `f4ad406226c27ed16bcd98c9b6408934c9f00f00`
- Change: community-scoped post/comment upvote/downvote policy
- Source: https://github.com/LemmyNet/lemmy/commit/f4ad406226c27ed16bcd98c9b6408934c9f00f00

The merged patch changes 22 files. It adds four independent community fields:
`post_upvotes`, `post_downvotes`, `comment_upvotes`, and `comment_downvotes`.
Each setting accepts `All`, `Local`, `Subscribed`, or `Disable`. New communities
inherit the instance defaults; community edits may update individual fields.
The settings are serialized in ActivityPub Group actors and imported from
remote Group updates.

Vote enforcement is part of the feature, not an optional follow-up detail. The
inbound vote path determines whether the actor is local or an accepted
subscriber. A disallowed vote is undone so existing reaction state is repaired;
merely rejecting the new activity would leave stale votes behind. Post and
comment upvotes and downvotes each select their own policy.

## Canonical BE comparison

Implemented so far:

- Database-backed settings storage for local groups, with permissive defaults
  and partial-field updates.
- `Pleroma.GroupVotePolicy` maps the four vote kinds to their corresponding
  modes and denies unknown values.
- A standalone Elixir smoke check passed 10 decision cases. This is not ExUnit
  or integration qualification.

Still missing:

- Moderator-facing read/update API and instance-default behavior at group
  creation.
- ActivityPub Group serialization and remote Group update import for all four
  fields.
- Policy checks on local vote creation and inbound Like/Dislike handling,
  including cleanup of votes that become disallowed.
- Capability-gated frontend controls and regression coverage for the complete
  create/edit/view workflow.
- Supported-runner ExUnit, API, and federation qualification.

The local Mastodon status favourite action delegates to `CommonAPI.favorite`.
The current inbound `LikeValidator` checks type, actor/object presence,
visibility, and duplicate likes, but does not consult group vote policy. The
searched ordinary status and Lemmy controller paths exposed no local
downvote endpoint; inbound `Dislike` support and any compatible user-facing
downvote action need a separate explicit decision rather than being implied by
the four stored settings.

## Disposition

This is an accepted product-level compatibility improvement, not a completed
matrix disposition. The storage and evaluator are useful groundwork but do
not satisfy the upstream behavior. Do not mark this commit or the Lemmy lane
closed until enforcement, federation, API, and UI behavior are implemented and
qualified end to end.
