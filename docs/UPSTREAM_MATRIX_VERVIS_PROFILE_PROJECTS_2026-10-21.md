# Vervis latest-head review: profile project participation

## Upstream range

- Repository: [`ForgeFed/Vervis`](https://codeberg.org/ForgeFed/Vervis)
- Current `main` head: `08ce4d8018a88d85618cde70a524dc5a2b3bb567`
- Latest feature commit: `a5e8cdcb3731cc8bfed1e3a387c37f3203edb9f5`
- Latest head change: `08ce4d8018a88d85618cde70a524dc5a2b3bb567`, removing mirror links now that this is upstream.

## Findings

The `a5e8` change adds a person's profile sections for teams, projects, and
components, including roles and delegated access. It also serves person
collections of ActivityPub `Relationship` objects using `HasMember` and
`HasCollab`, with the role in `instrument`, plus per-collaboration endpoints
for ForgeFed resource types. The newest `08ce` change is UI-only link cleanup.

## Local disposition

This is a useful native-profile pattern, but not yet a safe federation behavior
to port. The role and delegation model is Vervis-specific, and the reviewed
change does not establish a portable actor-level `projects` discovery link
contract. The BE currently has no `HasCollab` or `HasMember` ActivityPub
handling. Treating an inferred local project membership as a remote permission
would be incorrect, so no source change was made. A future interoperable port
needs a defined discovery signal, visibility rules, and role mapping first.

No tests, build, or deployment were needed for this no-port disposition.
