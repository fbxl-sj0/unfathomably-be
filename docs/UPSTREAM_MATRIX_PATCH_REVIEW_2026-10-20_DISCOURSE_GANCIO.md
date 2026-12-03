# Upstream Matrix Patch Review: Discourse ActivityPub and Gancio

Review date: 2026-10-20

## Source identities and reviewed heads

- Discourse ActivityPub: `discourse/discourse-activity-pub`, `main`, latest
  observed commit `d89d1b0131bb`.
- Gancio: official repository is
  `https://framagit.org/les/gancio`, branch `main`, latest observed commit
  `f5fab326ead2`. The old GitHub-style `les/gancio` path returns 404 and is not
  the current upstream. Gancio's current release line is 2.0.0-beta.7; the
  observed `main` head is newer than that release.

The Discourse ActivityPub API returned its latest eight commits. Gancio's
Framagit API returned its latest ten commits. This is a bounded head review,
not a claim that either repository's entire history has been audited.

## Discourse ActivityPub

Reviewed the current head and commits `d89d1b0131bb`, `8fb01513a5a4`,
`7d2ef6f1be31`, `160f270952c2`, `4b17dce29367`, `8104d209e866`,
`c4da09efac7a`, and `1ab4633dedeb`.

- `c4da09efac7a` restricts an Announce signer's authority over nested
  activities to nested Create activities. Unfathomably's group path uses a
  different guard: for a foreign-authored nested activity it fetches the
  activity from its canonical ID and checks the returned ID, type, actor, and
  actor origin before processing it. Same-actor group operations remain
  handled locally. The embedded payload is not accepted as authority. No
  behavior change is warranted from this commit; the existing canonical-fetch
  boundary is the relevant defense.
- `7d2ef6f1be31` corrects a Rails polymorphic ActiveRecord association. The
  local ActivityPub object/attachment representation is not that association
  model, so there is no direct port.
- `4b17dce29367` and `160f270952c2` adjust Discourse plugin loading and
  reloadable patches. Those lifecycle hooks do not map to the BE runtime.
- `8fb01513a5a4` makes a Discourse username-length test derive its limit from
  the active site setting. The corresponding literal-setting pattern is not
  present in the searched Pleroma test tree.
- `8104d209e866` is a Ruby `json` dependency update; it does not apply to the
  Elixir dependency graph.
- `d89d1b0131bb` is French localization work. `1ab4633dedeb` replaces a
  Discourse-specific `user.groups` client field with `visibleGroups`.

## Gancio

Reviewed the latest ten commits on the official Framagit `main` branch,
including `ea03156de13a`, `7cb0fca40765`, `4cad467ec2dd`,
`f1ab546a407c`, `3c39831f8842`, `79765258b1bd`, and the current merge head.
The reviewed release history also includes the completed-task retry change
`59750ff` and the Event `displayEndTime` work `ce46f83`.

- The Event `Place.name` schema has changed during this window. Unfathomably's
  current Event normalization already accepts a Place without a name when it
  carries meaningful address or coordinate data, and removes empty scaffold
  locations. No change is needed for this interoperability case.
- `f1ab546a407c` fixes Gancio's event-list cache validator by combining the
  latest event update time with the public settings that affect the home event
  list. Its implementation depends on Gancio's conditional HTTP cache layer;
  it is not a drop-in change for the current ActivityPub Event controller.
- `ea03156de13a` adds owner/editor/admin-scoped private metadata for Gancio
  event integrations. It is intentionally excluded from the UI and federation.
  Unfathomably has no matching event-plugin metadata consumer, so introducing a
  generic private metadata store without a concrete workflow would add schema
  and API surface without user value.
- `79765258b1bd` computes Gancio's application actor URL from live settings.
  Unfathomably's actor identities are persisted protocol identities, not a
  transient module-level application constant; changing their URL dynamically
  would need a migration and alias policy, so this is not copied as written.
- `59750ff` prevents a completed non-repeating in-memory task from being
  invoked again by Gancio's custom scheduler. Oban jobs have explicit terminal
  states and separate uniqueness/cleanup rules, so the scheduler flag is not a
  direct port. Keep this as a comparison point for future scheduler-specific
  failures rather than adding duplicate completion state to workers.
- `7cb0fca40765` corrects Gancio's own `show_federated` filtering and cache
  behavior. Its query parameter and collection settings are Gancio-specific;
  it does not demonstrate a defect in Unfathomably's event timeline.
- `3c39831f8842` adjusts Zod default semantics, and the remaining recent
  changes are Gancio configuration/tooling cleanup or test maintenance.

## Audit disposition

No product patch was justified by these two bounded commit windows. The
security, Place normalization, and job-lifecycle lessons were compared against
their actual local boundaries rather than copied across incompatible stacks.
The Gancio source identity correction is recorded here so future matrix refresh
work uses Framagit instead of the stale GitHub-style path.
