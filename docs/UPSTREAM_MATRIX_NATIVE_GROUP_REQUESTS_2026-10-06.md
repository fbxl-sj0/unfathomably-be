# Native group request lifecycle comparison

## Peer evidence

Bonfire `65cb2654ab8c28ff079262e4796a546508cf318a` adds a distinct
`join_request` action and label. Its remaining changes are gettext extraction
context, not implementations of approval or cancellation.

Unfathomably uses ActivityPub Follow/Accept/Reject for federation compatibility
and explicit local membership rows for roles, approval and bans. A group that
requires approval is not automatically a private-content group.

## Native repairs

- Join and approval use the existing policy-preserving follow synchronizer.
  Previously their final ordinary-member upsert could demote an owner or
  moderator, even after the follow synchronizer had correctly retained the role.
- Rejection uses the existing unfollow synchronizer, which removes ordinary
  memberships without deleting manager policy or a retained ban.
- Accepted membership suppresses stale pending-request state in the API and FE.
- Join feedback uses returned membership state. Group action failures use the
  current centralized API error handler rather than the obsolete `json()` call.
- Membership persistence failures follow the normal error return path rather
  than failing an unconditional successful-result match inside join.

## Scoped qualification

The required local PostgreSQL suite has thirteen cases covering roles,
approval, cancellation, stale pending state, bans, authorization and leaving.
FE qualification includes the existing action-selection controls, one stale
state regression, and four mutation-feedback/error-delegation regressions.

Checkpoint `native-api-ui-137` records the actual results and byte identities.
These tests do not prove remote signed delivery, all notification workflows,
concurrent ban/promotion synchronization, cross-node cache behavior, full release
qualification or deployment. Those requirements remain in the audit ledger.

<!-- end of UPSTREAM_MATRIX_NATIVE_GROUP_REQUESTS_2026-10-06.md -->
