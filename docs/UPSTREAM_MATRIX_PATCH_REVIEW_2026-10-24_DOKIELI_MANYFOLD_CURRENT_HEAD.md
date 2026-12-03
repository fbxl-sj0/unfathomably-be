# Unfathomably BE upstream matrix review

## 2026-10-24 dokieli and Manyfold current heads

This receipt closes the two available current-head refs that did not have an
exact-SHA patch-review receipt in `UPSTREAM_MATRIX_HEADS_2026-10-24_PROVIDER_API.csv`.
It does not modify the separate historical commit ledger.

## Manyfold

- Repository: `manyfold3d/manyfold`
- Head: `5c5208ed7a5c73e5c0979e6591eb147b751acd64`
- Change: replace the deprecated F3D thumbnailer option
  `translucency-support` with `blending`.
- Disposition: no port. The local model preview is browser-rendered with
  Three.js; a bounded search of canonical BE/FE source found no F3D executable
  invocation or matching option to update. Importing a server-side F3D command
  option would add unrelated runtime coupling rather than fix local behavior.
- Source: https://github.com/manyfold3d/manyfold/commit/5c5208ed7a5c73e5c0979e6591eb147b751acd64

## dokieli

- Repository: `linkeddata/dokieli`
- Head: `a70c9eaa65319e762b378b5cf4384a92ee1ee99a`
- Change: set a 7em minimum width on select controls in dokieli's ProseMirror
  table cells so those editor columns remain usable.
- Disposition: no port. Neither canonical FE nor BE has that table-cell editor
  or its `data-select` controls; the CSS change has no equivalent local UI.
- Source: https://github.com/linkeddata/dokieli/commit/a70c9eaa65319e762b378b5cf4384a92ee1ee99a

## Current-head coverage and limits

- The provider snapshot contains 54 refs: 50 with an API-confirmed head and
  four whose providers did not return a usable head.
- Before this receipt, 48 of the 50 available heads had exact-SHA matches in
  the patch-review receipts. This receipt adds the remaining two, yielding an
  exact-SHA receipt join of 50/50 available heads. This does not mean 54/54
  refs were available or reviewed.
- Unresolved refs remain FediGroups (Gitea response omitted the SHA), Friendica
  addons (GitLab returned 404), microblog.pub (SourceHut returned 418), and
  Pleroma (GitLab returned 404). They are not counted as reviewed.
- No product source, BE/FE changelog, test result, build, or deployment changed
  in this batch. The separate poll-option fix remains unqualified and
  undeployed.
