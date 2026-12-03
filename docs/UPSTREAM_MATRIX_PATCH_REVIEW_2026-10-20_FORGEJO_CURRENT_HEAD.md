# Upstream Matrix Patch Review: Forgejo Current Head

Date: 2026-10-20

## Source window

Official Forgejo API: `forgejo/forgejo`, branch `forgejo`. The 20 newest
commits end at `fed38e6b9f7aff2e27e6c58696c4ef878b9b385c` (2026-10-20).
This review supplements the already-reviewed MFA recovery commit
`a91d1722febd8833bb5e77fae91265a65eba82fb`.

## Patch dispositions

- `fed38e6b9f7aff2e27e6c58696c4ef878b9b385c` adds a fallback permission
  change for Forgejo's Unix-domain listener on macOS. Unfathomably's production
  BE runs on Linux and does not own the reverse-proxy Unix socket; no port.
- `0475ce4868b9110dd69c7e4a4f24d37ff5fd1e10` migrates Forgejo's toast helper
  and related frontend imports to TypeScript. This is a typing/toolchain
  refactor, not an ActivityPub or user-visible behavior change.
- `b00a6fc9a7f158b978b5c78f0ab6f1998f3482ae` changes Forgejo's Git
  pre-receive behavior when a mirror push deletes a non-AGit pull-request ref,
  allowing unrelated mirrored refs to proceed. Unfathomably has no Git push or
  pull-request mirror receiver; no port.
- `162ee1d34a10cc5e2b5802c5ff9e832052a511df` preserves paragraph breaks in
  Debian package descriptions. Unfathomably does not render Debian package
  metadata; no port.
- `c85bf03a5306d5762a3a1942f310dde63fcc579a` accepts versioned GitHub vendor
  media types such as `application/vnd.github.v3+json` when selecting Forgejo's
  GitHub-compatible response behavior. Unfathomably does not implement that
  GitHub API; its ActivityPub content negotiation is a separate contract, so
  this matcher is not copied.
- `ef2b452fdaf858c560b8a6d048ef3c4573362869` changes Forgejo's Renovate
  schedule for tool-version updates. It does not affect runtime behavior.
- The remaining 13 commits in the window update Forgejo-specific Go, Vue,
  Vite, Swagger UI, model-viewer, xz, mockery, and JavaScript dependencies.
  They are not dependencies of the Unfathomably BE or FE and do not provide a
  direct version update to apply here.
- `a91d1722febd8833bb5e77fae91265a65eba82fb` remains separately dispositioned
  in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_FORGEJO_MFA.md`; its local OAuth
  missing-token repair was already implemented there.

## Result

This closes the Forgejo current-head window through Oct 20. No additional BE
or FE behavior change was justified. No tests, build, or deployment were run
for this review.
