# Upstream matrix patch review, Batch 71

## Bonfire application, 2026-10-12 through 2026-10-19

Reviewed the current `bonfire-networks/bonfire-app` seven-day window through
`b76a51b8fbc8003eebb2ed0f68c057ad08ec0597`. The window contains 38 commits;
most changes are localization, dependency locks, release workflow, or
deployment configuration.

### Applied

- Bonfire added the LitePub `capabilities.acceptsJoins` JSON-LD terms and
  documents that Smithereen uses the field to expose its native Join action.
  Unfathomably already validates and processes inbound Join for local Groups,
  accepting open-group requests and retaining closed-group requests as pending.
  Local Group actors now advertise this supported behavior, and the local
  LitePub context maps `acceptsJoins` to its namespace.

### Reviewed, not ported

- Bonfire's dead-host probe fraction and one-week cap are not needed as a direct
  port: Unfathomably already has a bounded reachability scheduler that samples
  dormant unreachable hosts and a worker that probes them without waiting for
  new inbound traffic. Retain the existing scheduler and avoid a second retry
  policy with competing timing semantics.
- The Bonfire comments cite FEP-9b2b for SKOS `broader`, `inScheme`, and
  `narrower`. The current official FEP repository did not contain a 9b2b
  document, and the cited public URI did not resolve during this review. Do not
  add these terms or describe them as an approved FEP until an authoritative
  specification is available.
- Bonfire's recent coordination flavour, theme/configuration, CI, Docker, and
  optional thread-locking plugin changes are application-specific and do not
  establish an ActivityPub behavior change suitable for this backend.

## Owncast reconciliation

The canonical test target is Owncast v0.3.0. The earlier `0.25` reference was a
false copy/version transcription; v0.2.5 is the predecessor, not the target.
Keep the v0.3.0 smoke lane and its documented accepted reply/mention behavior
as canonical. No further Owncast source change is selected in this batch.

## Scope status

This batch closes the Bonfire seven-day review and Owncast version
reconciliation. It does not complete the remaining matrix lanes. No test,
build, or deployment was run as part of this patch batch.
