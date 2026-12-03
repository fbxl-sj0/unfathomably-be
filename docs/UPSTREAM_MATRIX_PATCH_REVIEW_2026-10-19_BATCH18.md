# Federation matrix patch review, batch 18

Date: 2026-10-19

Project: Bonfire ValueFlows (`bonfire-networks/bonfire_valueflows`)

The GitHub API reported main-branch head
`95039de2a043a80bd68ed2ef0c2b31bee8427599` on 2026-10-18. The 12 newest
commit subjects were screened and two implementation commits received
patch-level review. This is not a review of all ValueFlows commits in 2026.

## Patch-reviewed commits

- `95039de2a043a80bd68ed2ef0c2b31bee8427599`, preserve a task's provider and
  receiver when a partial update changes only completion state; an explicitly
  present `provider: nil` still clears the assignment. The regression tests
  cover both omitted-field preservation and explicit unassignment. This is a
  useful invariant for any mutable ValueFlows intent API. The local
  `useCoordinationDiscovery` hook is explicitly discovery-only and does not
  execute economic actions; no matching mutable local intent record or update
  route was established. Do not add assignment semantics to a read-only search
  projection.
- `59ce9a44a400ff9b61b86f4ad3452be181cd6fe1`, wire the current user into intent
  queries and apply Bonfire boundary filtering at query time; also correct a
  creator-column migration and add explicit provider, due-date, and ordering
  filters. Query-level authorization is the right pattern for Bonfire's
  boundary model, but it is not a drop-in change for this app's Visibility and
  object authorization queries. The migration correction is specific to
  Bonfire's schema. No port selected.

## Disposition

Two implementation commits received patch-level review; no code change was
selected. Current local coordination support discovers and renders records but
does not provide full ValueFlows assignment/completion actions. That remains a
product capability gap, not a defect in the existing read-only discovery hook.
No tests or deployment were performed for this audit-only batch.

Primary sources:

- https://github.com/bonfire-networks/bonfire_valueflows/commits/main
- https://github.com/bonfire-networks/bonfire_valueflows/commit/95039de2a043a80bd68ed2ef0c2b31bee8427599
- https://github.com/bonfire-networks/bonfire_valueflows/commit/59ce9a44a400ff9b61b86f4ad3452be181cd6fe1

<!-- end of batch 18 -->
