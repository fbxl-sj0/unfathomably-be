# PieFed serial-downvoter and workflow patch review

Repository: `rimu/pyfedi`, branch `main`
Commit: [`6e01dbb25fb45d69e861ddd6d8f500acbf50d07f`](https://codeberg.org/rimu/pyfedi/commit/6e01dbb25fb45d69e861ddd6d8f500acbf50d07f)
CSV disposition: `reviewed_no_safe_transferable_change_closed`

## Findings

- The new gallery button state is selected by `Instance.software != 'lemmy'`. That is a software-label assumption rather than evidence that the remote community accepts gallery objects. It conflicts with Unfathomably's capability-based behavior rule and was not copied.
- The serial-downvoter report flags a voter after a burst threshold. The associated account-history route queries all downvotes without a time bound or result limit and renders target identities and timestamps. Even with admin permission checks, this creates an unbounded query and a high-risk false-positive signal. Do not present this heuristic as proof of abuse or use it to trigger moderation.
- Favorites-first community selection has no local group-favorites model or picker to extend. Adding a new favorite-group subsystem solely to reproduce ordering would exceed this commit's justified scope.
- Reposter metadata is already rendered by the backend account view through `Pleroma.Web.ActivityPub.ActorExtensions.reposter?/1`; this commit does not supply a missing BE implementation.
- PieFed's exported settings note-key change has no matching FE settings-export workflow. Unfathomably's `Pleroma.UserNote` is an account-note API, not the same exported preference record, so changing its response shape would be incorrect.
- The removed TomSelect setup belongs to PieFed's server-rendered community forms and does not map to the React Soapbox FE.

## Outcome

- No runtime source, dependency, changelog, or deployment changes were justified.
- No tests or builds were run.
- The current CSV shows the separate gallery attachment/alt-text row as closed; its existing receipt was left untouched.
