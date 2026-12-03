# Castling.club, Manyfold, and Bonfire head review - 2026-10-20

This is a scoped current-head and selected-patch review, not closure of each
project's full historical or seven-day commit window.

## Castling.club

- Current head `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` merges dependency,
  Node/Nix, and lockfile updates. It also adds npm's seven-day minimum release
  age setting.
- The useful supply-chain control is already configured for our FE as Yarn's
  `npmMinimalAgeGate: "1w"`. No duplicate npm config or dependency changes are
  appropriate; the BE uses Hex rather than npm.
- No ActivityPub behavior change was present in this head patch.

## Manyfold

- Current head `7a5411e5aa209aa5af19017f48a43edc7bfd5d8c` separates CI test jobs
  by database and extracts a shared test action. This is test-infrastructure
  work, not an interoperable application behavior change.
- Selected product patch `82133ca01504545a44baaba014ddc3801c717a70` makes the
  server-side F3D renderer's output resolution configurable over a bounded set
  of sizes. Unfathomably does not invoke F3D to render model thumbnails: its
  Manyfold preview path validates a public model actor and same-origin file
  link, then leaves model transfer to the browser. There is no remote protocol
  field controlling the Manyfold renderer, so no local resolution setting was
  added.

## Bonfire

- Current head `cafbb23cffbe4dcbf40a391afff658e312c536a1` is a release version
  bump and generated localization context updates; it changes no runtime
  federation behavior.
- Commit `30ede37d5faee0db792ede9edb74af22e3d56c86` adds the SKOS `narrower`
  JSON-LD term. The BE already maps it as an IRI-valued property alongside
  `broader` and `inScheme`, so no additional change is needed.
- Commit `8f4159527f57224388cf981f0ea25678bc5cdffe` documents an email-link
  grace setting in the sample environment and clarifies confirmation-link UX.
  The implementation itself is not part of that commit and is not treated as
  reviewed here.

## Scope limits

- The 35-commit Bonfire seven-day window and the 100-row Manyfold API page are
  not fully patch-dispositioned by this receipt.
- No BE runtime code, database migration, dependency, or deployment changed in
  this review.
