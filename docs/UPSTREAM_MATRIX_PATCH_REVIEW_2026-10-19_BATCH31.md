# Upstream matrix patch review, 2026-10-19, batch 31

## Scope

This batch refreshed four source heads and inspected selected behavior-bearing
changes. It is not a full review of the matrix or of each project's history.
Earlier batch counters conflict and overlap, so this note does not publish a
new aggregate numerator.

## Iceshrimp JS

- Current `iceshrimp/iceshrimp` head: `feee759dc4e8b54c96917a82da654589f490c5cb`
  (2026-10-18), `[backend] Always enforce secureMode`.
- The change removes the optional `secureMode`/`privateMode` gate from the
  signed ActivityPub fetch validator. The current commit changes the validator
  and its actor, collection, followers, following, and outbox routes.
- Unfathomably already has operator-selectable `authorized_fetch_mode`
  (`disabled`, strict, or hybrid) and narrowly scoped exceptions. Making signed
  fetch mandatory by default would change public actor/object discoverability
  and break peers that do not sign GETs. Keep the current compatibility modes;
  do not transplant Iceshrimp's project-wide policy as an unconditional rule.
- This was a targeted control-flow review of the security change, not a full
  audit of the 344-file commit or a qualification of either implementation.

Primary reference: <https://iceshrimp.dev/iceshrimp/iceshrimp/commit/feee759dc4e8b54c96917a82da654589f490c5cb>.

## Lemmy

- Current `LemmyNet/lemmy` main head: `fc640cf86a130bc897d83dbd06d84c3c7d9b16e3`
  (2026-10-14), an Extism/Rust version update.
- Reviewed `75c14a94fe4aaad58d534491ab488b983b49f48b`, which marks the
  personalized front, notifications, and moderator-log RSS responses
  `Cache-Control: private`, while leaving public RSS feeds cacheable.
- The local RSS surface found in this pass consists of user and tag feeds; no
  personalized front, notification, or modlog RSS endpoint was identified.
  No cache-header change is justified without such a private response.

Primary references: <https://github.com/LemmyNet/lemmy/commit/fc640cf86a130bc897d83dbd06d84c3c7d9b16e3>,
<https://github.com/LemmyNet/lemmy/commit/75c14a94fe4aaad58d534491ab488b983b49f48b>.

## Mbin

- Current `MbinOrg/mbin` main head: `9597a5d3685e0e79e538a61fb0b69816da9c852a`
  (2026-10-12), reusable grid/layout helpers used in list rows.
- The inspected change consolidates Twig/SCSS presentation rules and updates
  notification-controller tests. It does not change ActivityPub behavior or a
  portable API contract; no FE layout utility was copied.

Primary reference: <https://github.com/MbinOrg/mbin/commit/9597a5d3685e0e79e538a61fb0b69816da9c852a>.

## Ibis

- Current `Nutomic/ibis` master head: `4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5`
  (2026-10-16), moves documentation into the repository and updates editor
  links. The inspected diff has no federation behavior change.

Primary reference: <https://github.com/Nutomic/ibis/commit/4cf6aba95d3b1a7a2046396c82d18c2c3fc447d5>.

## Disposition

- Four source heads were observed; whether each was already included in an
  earlier overlapping aggregate remains to be reconciled.
- No BE/FE runtime change, changelog entry, test, build, deployment, or
  migration was made in this batch.
- Continue refreshing the unresolved source census and investigate the
  previously recorded exact-origin binding question for actorless
  `FeatureRequest` before changing authentication behavior.
