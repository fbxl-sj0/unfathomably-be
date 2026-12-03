# Upstream matrix current-head review

Head refresh receipt: `UPSTREAM_MATRIX_HEADS_2026-10-23T014710Z_HTTP.csv`.
The existing refresh helper resolved all 54 configured branch refs. This report
records five exact head diffs reviewed in this pass; it does not claim the full
matrix has been patch-reviewed.

## Exact head dispositions

- Discourse `575d631684bf542cce5a1c5bb2e4f9958aee977f` (parent
  `ed3278ea76b63c78a6e0979c4a9bb2a9ac6f4255`): adds optional DSA moderation
  appeal instructions when a dedicated appeal email is configured. The local
  backend has no matching appeal setting or notice workflow. Reusing the
  generic instance contact address would make an unsafe assumption, so no
  direct port is justified.
  [Upstream commit](https://github.com/discourse/discourse/commit/575d631684bf542cce5a1c5bb2e4f9958aee977f)
- Discourse ActivityPub `d89d1b0131bbce4dc4102b1409f797be39b41961` (parent
  `8fb01513a5a427d538aafa6841d494bca98b86de`): locale-only French translation
  update. No runtime or federation behavior to port.
  [Upstream commit](https://github.com/discourse/discourse-activity-pub/commit/d89d1b0131bbce4dc4102b1409f797be39b41961)
- Misskey `fbd637afce6321294c3fcc289adad622c0722780` (parent
  `27a426c02d8b43fd5deec9f4fd9b653869ef8b35`): updates `sanitize-html` from
  2.18.0 to 2.18.1 in Misskey's backend and frontend and adjusts its pnpm
  policy. The canonical FE uses Yarn and has no `sanitize-html` dependency in
  the inspected JavaScript manifests; its existing `.yarnrc.yml` already sets
  `npmMinimalAgeGate: "1w"`. No dependency or policy change is warranted from
  this patch.
  [Upstream commit](https://github.com/misskey-dev/misskey/commit/fbd637afce6321294c3fcc289adad622c0722780)
- Castling.club `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` (parent
  `06da30c8ed89ee1a839c40f3e59f345898a63f1a`): dependency and toolchain
  updates, including Node 26 and NixOS 26.05. No chess or federation behavior
  changed. Its seven-day package-age guard is already represented by the FE's
  Yarn age gate; the Node/Nix changes are not portable to the Elixir/FE runtime
  stack.
  [Upstream commit](https://github.com/stephank/castling.club/commit/9425d14be5c78941fbb4d5efecda6ee4dff34eb9)
- Fedify `756933d07ed00530bfadf73e176563dcdeb4a7ed` (parent
  `2014cb035afcc09e8de7520ee55f8dc04215ebee`): separates authenticated
  principals from a declared activity actor, adds guarded actorless FEP-7aa9
  FeatureRequest support, and preserves one JSON-LD interpretation across
  queued verification and dispatch. The local Phoenix path already binds a
  verified signer to a payload actor, rejects unsigned actor claims, checks
  signed activity ID origin, and has an explicit signature-actor path plus
  issuer-bound feature grants. The local JCS proof verifier does not resolve
  remote JSON-LD contexts, so Fedify's context-snapshot queue machinery is not a
  direct port. No wholesale architecture change is justified by this diff.
  The separate signature-document regression from Batch H remains
  unqualified; no test pass is claimed here.
  [Upstream commit](https://github.com/fedify-dev/fedify/commit/756933d07ed00530bfadf73e176563dcdeb4a7ed)

## Cross-checks and state

- WAFRN head `eb538e20402244b9335f6548369cb658d8beb9da` was already reviewed in
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_WAFRN_POLL_VOTES.md`. This pass
  confirmed local inbound Note-to-Answer normalization and outbound Answer-to-
  Note serialization are both covered in source and focused regression tests.
  No additional poll-wire patch was needed.
- Pleroma `develop` remains at `256c493ec6935ccc9994d4c3b1126cba779bce12`,
  the already-reviewed head.
- Product source files and product changelogs were not changed in this pass.
  No tests, builds, or deployments were run. The Fedify Batch H test remains
  unqualified due to the previously recorded Windows `erlang.mk` path issue.
- Matrix state: 54 of 54 configured refs resolved; five exact current-head
  diffs patch-reviewed in this pass. All other refs still require exact
  comparison with their current review receipts. The full matrix objective
  remains open.
