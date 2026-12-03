# Upstream Matrix Patch Review 2026-10-23 Batch AE

## Scope

Revalidated Funkwhale commit `3d2c8aa895b001f57baabf20d59c37b4cb153c35`,
"fix(front): put instance settings out of modal in about page and fix some
visual inconsistencies", for `native-api-ui-085`. The retained native behavior
comparison is documented in
`UPSTREAM_MATRIX_NATIVE_SERVER_FACTS_2026-10-05.md`.

## Current-source evidence

The exact server-facts receipt records Node 26.12.1, Vitest 5.0.3, two files,
22 passing tests, and exit 0. Its current-source hashes still match canonical
FE for `src/features/server-info/index.tsx`, `server-facts.tsx`,
`server-facts.test.tsx`, and `server-facts-routing.test.ts`.

The remaining current-source files that changed after the earlier 47-test
review also match the later isolated FE capture: the About page, the native
source-item card and its test, and `src/hooks/useInstance.ts`. The strict FE
capture passed all 3,942 tests across 485 files and completed its production
build. Its overall exit was 1 at `deps:check`; it ran on Node 24.16.0 while the
FE pins Node 26.12.1. The strict log SHA256 is
`D28FE4C7A355F553DA2598C7788D294D61F5F5413AE7C4322D7F2D53EACC67C0`.

The FE `CHANGELOG.md` now records published server policy, safe limits,
advertised translation/network features, and the About link. Browser, pinned
toolchain strict qualification, and immutable release deployment remain open.

## Disposition

The exact ledger row is now
`native_public_server_facts_workflow_focused_qualified_release_pending`.
The Native API/UI tally moves from 1,370 dispositioned / 42 open-revalidation
to 1,371 / 41 / 1,412 total. No application source or live node changed in
this revalidation.
