# Upstream matrix review: WordPress summary and Misskey Move

## WordPress ActivityPub post summary

- Reviewed official commit `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1` from
  `Automattic/wordpress-activitypub` through the GitHub commit API.
- The commit derives the outgoing ActivityPub summary from the rendered,
  filtered excerpt, cuts the teaser at WordPress's `<!--more-->` marker even on
  the post permalink, and retains the title of a Details block in the excerpt.
- The local Mastodon status view maps ActivityPub `summary` to `spoiler_text`
  and returns its sanitized text in the status extension. This is the expected
  Mastodon-compatible representation of a remote summary/content warning. No
  safe receiver-side code change follows from WordPress's publisher-specific
  excerpt construction; special-casing the remote software would risk changing
  author-supplied content-warning semantics.
- Disposition: reviewed, no local runtime patch warranted. No source behavior
  or aggregate matrix denominator changed.

## Misskey account Move to a local destination

- Reviewed Misskey PR #18023 through the official GitHub page. As of this
  check on 2026-10-20, GitHub reports the PR as open, so it is not treated as
  merged or landed. The proposed implementation reloads a local move
  destination by database ID because the local user's remote-URI field is
  null, then compares move addresses using the platform's canonical user-URI
  helper. Its federation test covers followers on the destination server.
- The local `Pleroma.UserRelationshipMove` helper copies local reblog-mute
  preferences; it explicitly does not perform follow migration. The local
  outbound Move builder uses `ap_id` for actor/object/target identifiers.
- The canonical inbound Move regression test, `an inbound remote Move transfers
  only opted-in local followers to a local target`, covers a local destination
  with the old actor in `also_known_as`. It verifies that opted-in followers
  are queued and transferred, while opted-out followers remain on the old
  actor. This is the relevant local behavior; the null-URI failure described by
  Misskey is specific to its destination-user lookup and is not reproduced by
  this local path. Keep the explicit follower opt-in; do not broaden migration
  without consent evidence.
- Disposition: no port warranted. Existing canonical test coverage already
  handles inbound remote Move to a local destination under the local opt-in
  policy. No source behavior or test was changed in this review.

## Lemmy ActivityPub ID-or-embedded object handling

- Screened Lemmy commit
  `9443712581fffaa36dc022d57382f05cf13b01aa`, which changes 25 files to accept
  ActivityPub objects as either IDs or embedded objects across activity types.
- Focused the local comparison on `UndoValidator`: it accepts a binary object
  ID or an object map containing a binary `id`, then resolves the stored
  activity before checking activity presence and actor ownership. No gap was
  found for this Undo representation.
- Disposition: the focused Undo shape is already covered; the remaining files
  in the 25-file upstream change have not been patch-reviewed, so the commit is
  not marked fully closed. No implementation or test is claimed.

## Matrix accounting

- These are commit-level dispositions, not completed source-backed project
  lanes. Neither item changes the 52 behavior-lane denominator or the
  unreconciled historical commit totals.
- The historical receipt index still has SHA-only references, so its eight
  window hits cannot be used as exact repository/SHA completion evidence.
- Next: continue the 24 previously unrefreshed matrix-head checks and finish
  patch-level review of the remaining Lemmy activity shapes. Keep head refresh,
  commit dispositions, and completed project lanes as separate counts.

No test, lint, build, deployment, or live service change was performed.
