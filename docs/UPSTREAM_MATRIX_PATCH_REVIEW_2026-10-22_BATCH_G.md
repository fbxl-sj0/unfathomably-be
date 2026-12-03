# Upstream matrix patch review: Hubzilla and Funkwhale

## Hubzilla current head

The public Framagit API reported `95a57660bf2a51077140b067067ac32973dee9c9`
(`Version 11.4.2`) as the `master` head, committed 2026-10-20. The exact
behavior patches reviewed in this batch were:

- `9864fcba4933d015a4ee225de4414791c1097556`: query item actors for all
  successful item types, but limit object-cache insertion and post listeners to
  posts. This is Hubzilla `item_store` behavior; Unfathomably keeps Event
  validation, attribution, persistence, and event side effects in dedicated
  paths, so no direct code port was identified.
- `311b8b268a6d89282cc3c62b9209bd299ef9d11c`: do not flatten an Event Place
  name into Hubzilla's generic item-location string. `EventValidator` already
  keeps a structured Place with its name and coordinates. Added a focused test
  for that invariant in `event_external_validation_test.exs`.
- `d3c17444819eeabd28db7eed25515e4b4c94c607`: run `collapseHeight()` on initial
  page load and after page-item updates. The FE already measures status content
  through `useStatusContentCollapse` and its attached-node observer; no duplicate
  DOM pass was needed.
- `57e9e81d843df132d28ac92ae44e5c4dd9565629`: keep a Hubzilla DAV category
  directory view flat. No equivalent category-directory route exists locally.
- `21f0baa09515036aae4b4d1267643449a4933835`: URL-encode Hubzilla `mid` and
  item-hash query values. Those parameters belong to Hubzilla routes; no direct
  local route change was indicated.
- `90abe130676baba73e34c8c3bccd082e9b688a5a`: replace a verb exclusion with
  an item-root predicate in a channel query. The local federated group
  timeline marks ordinary group views as discussion-root-only and uses a
  separate reply mode. The behavior is already covered; Hubzilla's specific
  SQL predicate is schema-dependent and is not copied.

The version and changelog commits were treated as release metadata, not source
behavior.

## Funkwhale current release screen

Funkwhale 2.0.12's official changelog, dated 2026-10-15, lists an OAuth scope
validation security fix. The public GitLab commit feed/API did not return usable
commit metadata in this pass, so this is a release-note screen, not a
patch-level review.

The local OAuth authorization path already checks requested scopes against the
registered app scopes and separately role-gates administrative scope
descendants. Existing controller coverage rejects scopes beyond the app's
scope hierarchy. Do not impose a hard-coded global allowlist: local apps may
register extension scopes, which are an intentional compatibility behavior.
Revisit only if the exact upstream patch reveals a validation path not covered
by those checks.

## Remaining source-access gaps

- Iceshrimp's public repository page is visible, but the exact commit page and
  diff redirect to sign-in; its patch remains unreviewed.
- The FediGroups help page documents the hosted service, but no matching source
  repository was established. The separate `guysoft/fedigroup` alpha project
  is not assumed to be the same implementation.
- Hubzilla commit `90abe130676baba73e34c8c3bccd082e9b688a5a` still needs a direct
  local query comparison.

No runtime source change was warranted. The new regression test and this review
were not run or deployed in this batch.
