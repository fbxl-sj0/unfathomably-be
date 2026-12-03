# Upstream matrix patch review, batch R

Date: 2026-10-23

This is a triage receipt, not a completed patch-level review for either
repository. No matrix coverage count is reduced by these observations.

## Funkwhale

- The official Funkwhale 2.0.12 changelog, dated 2026-10-15, identifies a
  backend security fix as `Oauth validate scopes` and adds sharing audio files
  through object-sharing links:
  <https://docs.funkwhale.audio/develop/changelog.html>.
- The project GitLab commits page and its v4 commits API returned HTTP 502 in
  this pass; the browser surface was unavailable and web retrieval was blocked
  by robots. Therefore the exact patch, affected OAuth flow, and caller-visible
  scope validation are not established here.
- The existing local grant-validation and admin-role checks are not enough to
  claim parity without identifying the upstream vulnerable sink and its exact
  validation boundary. Keep the OAuth item open. The sharing-link feature is
  not a security patch and needs its own workflow comparison before any port.

## WAFRN

- The official Tangled repository listing surfaced commit `a81c46c7` with the
  subject `Fixes doubleposting`:
  <https://tangled.org/jbc.lol/wafrn/tree/main>.
- The repository page returned HTTP 403 when opened directly. This pass did not
  establish the full SHA, changed files, or behavior, so this is not a patch
  review and no local duplicate-delivery conclusion is made.

## Disposition

- Both items remain open for exact-source review. Do not infer that either has
  no local counterpart or is already fixed.
- The current matrix-head receipt and aggregate historical/API-UI workload
  counts are unchanged; neither observation is joined to an exact predecessor
  SHA receipt in this note.
- No product source, changelog, tests, build, deployment, or live service state
  changed in this pass.
- Next: resume with another accessible exact matrix-head diff while retaining
  these two items in the unresolved queue. Revisit the source endpoints when
  they return usable content.
