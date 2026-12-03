# Upstream Matrix Patch Review: Manyfold Model Workflows

Date: 2026-10-20

## Reviewed commits

- [Manyfold PR #6325](https://github.com/manyfold3d/manyfold/pull/6325), merged
  as `3c7da64`, adds an F3D/WASM renderer for model files beyond the existing
  Three.js renderer. The patch includes click-to-load, a size guard for
  automatic loads, progress and error states, and separate browser/CLI handlers.
  It also adds `unsafe-eval` to the script policy for WASM startup. That policy
  change is rejected for the default Unfathomably CSP. The useful part is the
  explicit workflow for unsupported model types; the FE now shows recognized
  model files as HTTP(S)-only links in the normal status-media surface.
- [Manyfold PR #7297](https://github.com/manyfold3d/manyfold/pull/7297), merged
  as `8415296`, adds a user-facing supported-format/function list. Its relevant
  architectural choice is deriving the list from registered handlers and
  supported environments instead of maintaining a second hard-coded catalog.
  Defer the equivalent Unfathomably capability page until the BE has an
  authoritative runtime capability source.

## Local implementation and qualification

- Canonical FE changes are in `src/components/status-media.tsx` and its focused
  test. They recognize model MIME types and extensions, preserve mixed media,
  reject non-HTTP(S) link targets, and keep model links behind the current
  visibility control. The FE changelog records the addition.
- The focused Vitest process reached its `RUN` banner but produced no case
  output for about one minute and was stopped to avoid an idle runner. The
  implementation and tests are therefore not qualified yet.
- The corresponding BE transport test remains blocked on this Windows host
  because compiling `:majic` requires Unix `arpa/inet.h`; no BE assertions ran.

## Scope and accounting

- This reviews two Manyfold PRs at patch level. The repository's current main
  branch SHA was not established, so this does not close its latest-head lane.
- The latest-head matrix baseline remains 4/51 lanes patch-reviewed, 3
  subject-screened, 43 not reached, and 1 rate-limited. Therefore 47 lanes still
  lack patch-level disposition. These lane counts are distinct from the 1,412
  historical commit-row snapshot and the 119-item Mastodon snapshot.

## Superseding current-head and upload-boundary follow-up (2026-10-20)

The official GitHub commits API resolves Manyfold's default-branch head to
`9a747df047d3013eb079f125d1f64e7171adbe45` (2026-10-19T10:54:06Z). The ten
latest entries screened at that head are dependency bumps or their merge
commits; they do not add a new federation or user-workflow behavior to port.
This resolves the earlier missing head lookup, but does not close the entire
Manyfold lane: older substantive commits still need patch-level dispositions.

Patch review of `74631f931451d64c7cbf1a41e3490efdc3119755` found a Manyfold
regression test for a traversal payload in the TUS upload ID. The local BE does
not use TUS IDs; its user upload path is derived from a generated UUID plus the
client filename and `Pleroma.Uploaders.LocalStore` rejects any `..` component
before creating the destination. Existing LocalStore tests cover raw traversal,
but not the complete client-filename-to-`Upload.store/2` boundary. Added that
end-to-end regression case to
`test/pleroma/upload_storage_policy_test.exs`. The test has not been run in
this pass, so it is not qualified. No runtime upload behavior changed.

Primary source: https://api.github.com/repos/manyfold3d/manyfold/commits?per_page=10

