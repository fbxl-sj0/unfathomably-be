# Upstream Matrix Patch Review - 2026-10-19 - Batch 35

## Scope

Patch-level review of four recent Gancio changes against the current
Unfathomably BE request parsing, FASP administration, and background-job
architecture. This is a source comparison, not a runtime qualification.

## Reviewed changes

- `70b7718f29632617410015b61d7de03bed024673` catches malformed JSON at the
  Gancio inbox route and returns HTTP 400. Unfathomably parses JSON centrally
  through `Plug.Parsers` in `lib/pleroma/web/endpoint.ex`; malformed bodies are
  represented by `Plug.Parsers.ParseError` and do not need an ActivityPub-only
  JSON decoder. No local parser change was justified by this patch.
- `ba12cfa2313f3459e80abc5086581bbbe77eb055` requires administrator access
  before an operator can untrust a remote Gancio actor. The analogous local
  FASP state-changing actions require the `admin:write` OAuth scope in
  `lib/pleroma/web/admin_api/controllers/fasp_controller.ex`. No access-control
  gap was found in this comparison.
- `59750fff5d3c637a43d0b8bf00e3895009b3db81` marks successful non-repeating
  in-memory tick tasks complete so later ticks do not invoke them again.
  Unfathomably uses durable Oban jobs with explicit completed, retryable, and
  terminal states; copying this task-manager flag would not map to our job
  lifecycle.
- `3ab1249d34c2fd54a30c0ddfce7b0fa509313315` adds a short retry schedule to
  Gancio's queued ActivityPub signing and delivery task. Unfathomably's Oban
  publisher already owns transient retry behavior and distinguishes permanent
  authorization failures. Replacing that policy with unconditional retries
  could retry terminal 401 responses, so no change was made.

## Result

No product source or changelog change was warranted in this batch. The reviewed
ideas are already covered by the corresponding local request-parser,
administrator authorization, and durable-job boundaries, or are specific to
Gancio's in-memory task manager. No tests, build, or deployment were run.

## Upstream references

- [Gancio 2.0.0-beta.7 changelog](https://gancio.org/changelog)
- [Malformed inbox JSON](https://framagit.org/les/gancio/-/commit/70b7718f29632617410015b61d7de03bed024673)
- [Admin-only actor untrust](https://framagit.org/les/gancio/-/commit/ba12cfa2313f3459e80abc5086581bbbe77eb055)
- [Do not retry completed tasks](https://framagit.org/les/gancio/-/commit/59750fff5d3c637a43d0b8bf00e3895009b3db81)
- [Retry ActivityPub delivery task](https://framagit.org/les/gancio/-/commit/3ab1249d34c2fd54a30c0ddfce7b0fa509313315)
