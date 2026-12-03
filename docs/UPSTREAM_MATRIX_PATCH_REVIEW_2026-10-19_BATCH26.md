# Upstream Matrix Patch Review, 2026-10-19, Batch 26

## Scope

This batch advances current-head review across Takahē, Iceshrimp.NET, Loops,
WAFRN, and Gancio. It distinguishes exact patch review from subject-only
screening. No runtime source change was justified by the evidence gathered in
this batch. The current crash dump and protected migration controls were not
modified.

The matrix roster is 52 projects, but this note does not update the aggregate
review count: prior batch summaries contain overlapping head counts that still
need a deduplicated ledger.

## Findings

### Takahē

- Official repository: `jointakahe/takahe`.
- Current upstream head checked: `d45f22c9c2f5e4feec9f9692c36b8385d51ec981`
  (2024-08-28, environment changes). The repository has no newer source head
  visible than this one.
- The older signed-GET `Accept` change was compared against the local fetcher:
  Unfathomably uses the shared ActivityPub JSON Accept value, which includes
  both the ActivityStreams profile media type and `application/activity+json`.
  No local compatibility change is indicated by that commit.
- The admin announcement `success_url` fix is specific to Takahē's editor path.

### Iceshrimp.NET

- The correct matrix project is `iceshrimp/Iceshrimp.NET` on `iceshrimp.dev`;
  the similarly named legacy TypeScript project was excluded from this lane.
- Current head screened: `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9`
  (2026-10-17, frontend client-update wording).
- Recent dependency and frontend commits were screened. The source-host commit
  view returned its login page rather than the patch, so these are not counted
  as patch-reviewed. No implementation claim is made from their subjects.

### Loops

- Official repository: `joinloops/loops-server`.
- Current head screened: `6e3657f2f3452e1d242b4ca9191d7ea225250f65`
  (2026-10-19).
- The database-lock fix wraps related Video/Duet creation and scheduling in a
  transaction. The username-change work adds handle history/reservations and
  updates ActivityPub identity on a validated rename. The available patch
  output was incomplete, so these remain partial patch reviews, not exhaustive
  findings.
- No matching local defect was established from this evidence. No migration or
  username behavior should be copied without a focused comparison to local
  account-rename and transaction boundaries.

### WAFRN

- The project has moved from the archived GitHub repository to
  `wafrn/wafrn` on Codeberg.
- Current head screened: `0e1d009ac19ffc6a3d81560d7c8567eeb1f86847`
  (2026-10-17, CSS), with recent history also including a telemetry guard and
  custom-emoji size handling.
- The public patch request did not return a usable diff in this pass. This is
  subject-only screening; no code-level finding or local change is inferred.

### Gancio

- Official current head: `f5fab326ead2826a669f4a5b37a2f8ca5510a610`
  (2026-10-19, event metadata merge).
- Exact diffs were reviewed through the public Framagit API for the following
  upstream commits:
  - `59750fff5d3c637a43d0b8bf00e3895009b3db81`: successful one-shot tasks are
    marked complete so later scheduler ticks do not run them again; failed
    promises still enter the retry path.
  - `70b7718f29632617410015b61d7de03bed024673`: malformed ActivityPub JSON is
    caught at the inbox boundary and returned as a client error.
  - `2b4bf2e3f17f8fafb91b90ab5f46e3fedf4e4123`: HTTP Message Signature
    `created` seconds are converted to milliseconds before comparison with
    the millisecond clock.
  - `3f8f5a24e79fede2e0eee5d028d4c05d9f32af5a`: adds FEP-521a public-key
    storage and resolution paths for RSA and Multikey representations.
  - `5c4d8676f925f60ac993db18f8382ee5da9bdcd0`: validates collection page
    values as positive integers and uses a shared page-size constant.
  - `f5fab326ead2826a669f4a5b37a2f8ca5510a610`: adds namespaced private
    event metadata for plugin/API synchronization state, explicitly separate
    from UI rendering and federation.
- Local comparison: `ActivityPubController.inbox/2` checks
  `JSONSafety.storable?/1` before recipient resolution and returns HTTP 400
  when the parsed payload is not safe to persist. The endpoint uses
  `Plug.Parsers` with the JSON parser. The raw malformed-body error response
  was not exercised, so the Gancio behavior is a regression-test candidate,
  not a confirmed local defect.
- The Gancio one-shot scheduler and event-metadata facilities are application
  architecture, not ActivityPub requirements. The HTTP Message Signature
  timestamp patch is a different signature implementation from the local path;
  its seconds/milliseconds conversion must not be transplanted without a
  matching local RFC 9421 code path.
- No direct source change is selected from this batch. Follow-up qualification
  should specifically cover malformed JSON at the public inbox boundary if
  that behavior is not already asserted by an existing test.

## Batch disposition

- Exact or partial patch-reviewed: Gancio selected commits; Loops selected
  commits (partial output).
- Subject/current-head screened only: Iceshrimp.NET and WAFRN.
- Local compatibility compared: Takahē signed-GET Accept handling; Gancio
  inbox payload guard and parser placement.
- Confirmed local defects: none.
- Runtime source changes: none.
- Tests/builds/deployments: none.
- Remaining: reconcile unique project/head coverage across batches before
  publishing an aggregate percentage, then continue with distinct matrix
  projects and patch-level reviews.

## Primary upstream references

- Gancio changelog: <https://gancio.org/changelog>
- Gancio federation behavior: <https://gancio.org/federation>
- Takahē source: <https://github.com/jointakahe/takahe>
- Iceshrimp.NET source: <https://iceshrimp.dev/iceshrimp/Iceshrimp.NET>
- Loops commits: <https://github.com/joinloops/loops-server/commits/main>
- WAFRN source: <https://codeberg.org/wafrn/wafrn>
