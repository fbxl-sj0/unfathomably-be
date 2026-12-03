# Lemmy community vote settings patch review - 2026-10-21

## Upstream change

- Pull request: [Lemmy #6603](https://github.com/LemmyNet/lemmy/pull/6603)
- Final head: `4954afea2f451e17c4efa03446afe081820a120a`
- State: merged to `main` on 2026-10-20; 16 commits in the merged series.
- Scope: database schema and migration, community create/update APIs, ActivityPub
  Group serialization/parsing, local and incoming vote validation, and vote
  removal when a vote is no longer permitted.

The final contract has four per-community settings: post upvotes, post
downvotes, comment upvotes, and comment downvotes. Each setting uses `All`,
`Local`, `Subscribed`, or `Disable`. Community defaults come from site-level
settings. A `Subscribed` vote is accepted only for an accepted community
subscription. Removing a vote remains allowed. A newly disallowed vote removes
the previous stored vote and returns a specific vote-not-allowed error.

The Group ActivityPub object carries the four settings so that remote
Threadiverse peers can discover and honor them. This is not just a Lemmy web UI
feature: the backend owns the policy and applies it to both local requests and
inbound federated votes.

## Applicability to Unfathomably

This is a worthwhile port for local groups. It lets moderators choose whether
votes are open, limited to users local to the community, limited to accepted
subscribers, or disabled. It also reduces unwanted cross-instance vote traffic
without changing default behavior (`All`).

The local implementation is not a field-for-field transplant. Local groups are
represented by `Pleroma.User`; positive votes use Like and negative votes can
arrive through both Dislike and emoji-reaction paths. The policy must therefore
be checked at the shared local vote entry points and at inbound ActivityPub
processing, before notifications or stream fanout. Existing votes must be
removed only after the group setting has been successfully updated. Remote
subscription semantics need to use the existing group-follow/membership state,
not infer membership from hostnames or NodeInfo labels.

## Local integration surface

- BE group storage, validation, and defaulting: `Pleroma.User` and
  `Pleroma.Web.FederatedTarget`, with a database migration.
- ActivityPub round-trip: group actor serialization in `UserView` and remote
  group parsing in `ActivityPub`.
- API contract: `FederatedTargetView` plus group create/update request handling.
- Enforcement: `CommonAPI` local Like/Dislike paths and incoming `SideEffects`
  after resolving the target group's policy and the voter's membership.
- FE workflow: group schema, create privacy/settings step, edit-group form, and
  create/update hooks. Old servers should default to `All` and omit unsupported
  controls when capability metadata says group vote settings are unavailable.

## Reconciled disposition, 2026-10-21

**Partially implemented; vote cleanup remains open.** The earlier status above
was stale relative to the current canonical BE and FE trees. Source search and
the existing integration coverage show these parts are present:

- Local group vote modes are persisted with allow-all defaults, and remote
  Lemmy Group values are parsed with unknown modes failing closed.
- Local group updates require manager permission and save profile plus vote
  settings through the group update transaction.
- Group actor JSON and the federated-target API expose all four settings.
- The inbound ActivityPub pipeline checks Like/Dislike policy before activity
  side effects, and the local CommonAPI favorite path rejects a restricted
  vote. Integration coverage also confirms a previously stored vote can still
  be undone after its policy changes.
- The frontend group schema accepts nullable settings for older backends; the
  edit form exposes the four controls and the update hook submits them only
  when present. The focused `useUpdateGroup` Vitest suite passed 2/2 on
  2026-10-21.

The remaining product behavior is removal of already-stored votes that become
disallowed when a moderator tightens a group's policy. This needs a bounded,
transaction-safe cleanup design that preserves counters, notifications, and
federation semantics. Keep the Lemmy port open until that behavior is
implemented and qualified. The BE integration tests and full browser workflow
were not run in this reconciliation; no deployment is claimed.

## Evidence limits

The upstream merge state and changed-file list were retrieved from the GitHub
PR API. Current implementation evidence is source-level plus the focused FE
hook test; it does not qualify the complete BE/FE workflow or live federation.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_LEMMY_VOTE_SETTINGS.md -->

## 2026-10-21 correction: PR vote failure semantics

The prior note describing a global cleanup of votes after community settings
change was incorrect and is superseded. The merged PR #6603 (head
`4954afea2f451e17c4efa03446afe081820a120a`, merged 2026-10-20 13:27:09 UTC)
checks a user's attempted vote against the community's current vote mode. If
that attempted direction is disallowed, Lemmy removes that same user's existing
vote on the item and returns `VoteNotAllowed`; an explicit vote-removal request
(`None`) remains allowed. It does not schedule a community-wide purge when
settings change.

Do not add a group-wide cleanup worker based on the earlier interpretation.
Local parity for an attempted disallowed vote remains to be confirmed before
any product patch. The relevant Unfathomably routes call `CommonAPI.favorite`
and `CommonAPI.dislike`; ActivityPub pipeline policy validation precedes the
idempotent-like shortcut, but this audit slice did not establish whether the
failed request removes an existing local vote. No source, test, or changelog
change is claimed here.
