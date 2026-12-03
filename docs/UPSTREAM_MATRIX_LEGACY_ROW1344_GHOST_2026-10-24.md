# Legacy matrix row 1344: Ghost ActivityPub lockfile maintenance

Review date: 2026-10-24

Source: [TryGhost/ActivityPub commit 40c2cfb5d43f53608b7a8678cf86d368acb6651a](https://github.com/TryGhost/ActivityPub/commit/40c2cfb5d43f53608b7a8678cf86d368acb6651a)

## Disposition

The commit changes only `pnpm-lock.yaml` (287 additions and 289 deletions). It
does not contain an ActivityPub behavior change to port into the BE. The
dependency refresh did expose browser-side advisories in the canonical FE
dependency graph, so those dependencies were updated there.

- `@grpc/grpc-js` moves from 1.14.4 to 1.14.5, the first fixed release for
  GHSA-f596-whhp-79r4 and GHSA-m9gg-hp2v-232j. It is not present in the FE lock.
- `undici` moves from 6.28.1 to 6.29.0 in this commit. OSV identifies 6.29.1
  as the fixed 6.x release for GHSA-4qv8-2p9j-2685 and GHSA-xjj6-f33q-929c.
  The FE's explicit 6.28.1 resolution was raised to 6.29.1.
- Vite moves from 8.2.2 to 8.3.1 in this commit. The OSV fixed version for
  the affected 8.x advisories is 8.3.3; the FE resolves Vite 8.3.4.
- `@noble/hashes` moves from 1.4.0 to 1.8.0 in the upstream lockfile. The FE
  already resolves 2.0.1, so no change was needed.

The BE does not consume this JavaScript lockfile. The browser-side remediation
and advisory evidence are recorded in the FE changelog and canonical FE files.

## Canonical path reconciliation

The earlier reviewer lookup used the non-canonical spelling
`lib/pleroma/http/activity_pub_document.ex`. The canonical BE source path is
`lib/pleroma/http/activitypub_document.ex`; the reported missing file was a
lookup-path mismatch, not a missing implementation or a defect requiring a
source edit.

This receipt records the review result separately from the shared CSV ledger
so it does not overwrite concurrent ledger updates.

## 2026-10-24 current-source owner, security, and qualification reconciliation

This section supersedes the provisional overlap statements above and preserves
the original dated review as historical context.

### Source identity

- The exact commit is TryGhost/ActivityPub 40c2cfb5d43f53608b7a8678cf86d368acb6651a, parent 83f7b3715cf0ac80904b48599e8950d1404380b1. Its patch changes pnpm-lock.yaml only.
- Two independent downloads of the official commit .diff returned SHA256 60f80c21d96df6ea171ab441382d9fb6ef0793f6a0dfb261eeba22675e0a0751. The parent and head lockfiles match the diff's Git blob IDs: 2c4a86f5bd7a63bdff61f222dc2042d01c1ed989 and 366026d6bbe39d94a383dece7ccee9e4be58c0b3.
- The prior ledger hash 8743414d099beb71ac9122aa6806b766a8e8a6d131011179b68ab64e0fc26bf2 did not reproduce for the raw .diff bytes and is replaced with the verified digest above.

### Current dependency owners

- Parsed both pnpm lock documents at the parent and target, comparing package and snapshot sections with the canonical FE Yarn lock. The upstream lock changes 62 package-section names and 65 snapshot-section names, 65 unique names total. Thirty-nine names are shared with the FE graph; 26 have no FE owner.
- The FE lock already has the relevant maintained owners: Babel parser 7.29.9; OXC types 0.154.0 versus upstream 0.151.0; Rolldown and its platform bindings 1.2.14 versus 1.2.11; Vite 8.3.4 versus 8.3.1; and Undici 6.29.1 and 8.12.2 versus upstream 6.29.0.
- The FE's @noble/hashes 2.0.1 resolution satisfies its @exodus/bytes owner range, ^1.8.0 or ^2.0.0. It must not be downgraded to the upstream 1.8.0 resolution.
- The FE keeps es-module-lexer 2.3.2 because its current Vitest 5.0.3 owner requires ^2.3.2. The Ghost lock's 3.0.2 resolution is outside that owner range, so it is not copied.
- @grpc/grpc-js and the Google Cloud packages are absent from the FE package manifest and lock. No backend package owner exists for this JavaScript lockfile.

### Security mapping

- The Ghost @grpc/grpc-js 1.14.5 update is the patched release for [GHSA-f596-whhp-79r4](https://github.com/advisories/GHSA-f596-whhp-79r4) and [GHSA-m9gg-hp2v-232j](https://github.com/advisories/GHSA-m9gg-hp2v-232j); that package is absent from the FE graph.
- The FE's Undici 6.29.1 and 8.12.2 resolutions meet the fixed versions for [GHSA-4qv8-2p9j-2685](https://github.com/advisories/GHSA-4qv8-2p9j-2685) and [GHSA-xjj6-f33q-929c](https://github.com/advisories/GHSA-xjj6-f33q-929c).
- Vite 8.3.4 is above the 8.3.3 fix for [GHSA-9jrq-w75r-8gcw](https://github.com/vitejs/vite/security/advisories/GHSA-9jrq-w75r-8gcw), [GHSA-rq7h-c2jc-7f22](https://github.com/vitejs/vite/security/advisories/GHSA-rq7h-c2jc-7f22), and [GHSA-vfpm-58rq-9qcg](https://github.com/vitejs/vite/security/advisories/GHSA-vfpm-58rq-9qcg). The newer [GHSA-8g5g-mxqh-grgj](https://github.com/vitejs/vite/security/advisories/GHSA-8g5g-mxqh-grgj) affects Vite 6.4.4 only.

### Scoped FE qualification

- Node 26.12.1 and Yarn 4.18.1 were used. The native HTML owner test reported 16/16 passing.
- The Three/model-viewer workflow, core, and lifecycle tests passed 24/24 across three files; the scoped command exited 0. The canonical pair remains Three 0.186.1 and @types/three 0.186.0.
- The FE package.json and yarn.lock remained at SHA256 3920a554635f0290d873218062d857716677f61c77b6e352fdde81c2e0b4bf0e and 411d13188d14783286f893868d98abfff240603c57cb704f09619f9e56f7468c. The HTML plugin, shell, and tests remained at F71C82A0CB3B47B4BE72A03C71FE941690503D3A53D6E3566C5FF5556AF1E336, B72C395596CBA5C694B0925F2BF59996A1B41338502F219E28DECC273A15A02B, and 06CD64E27C264EA236B415BB875289E8736CF657112D6068AF168E8C459BD295. Model-viewer workflow, core, and lifecycle test hashes were 31916E4A540B47CA7BF7008C5580B1F75ED0095AE71339AE848240748A19720B, 6E2426B61F34F4F79F3E716ED47B1A9CFB37B0AF6134EFC04C84721BDD4EA5A1, and 91EBBCA936B2496C682C8EFC3D465C42878B820777C045816BBAD82FB178E851.
- The existing FE CHANGELOG already records the Vite/Undici security update and native HTML/Three changes. No duplicate changelog entry is needed for this lockfile-only no-port review.

### Disposition

The commit contains no ActivityPub behavior to port into the Elixir BE. Its FE-relevant owners and advisories are mapped to the current canonical FE graph, and the scoped HTML and model-viewer tests pass. Close this candidate as a reviewed no-port result. Full FE production build/browser qualification, remaining BE release qualification, and the social-b then social-a rollout remain pending.
