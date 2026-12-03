# Mastodon ESLint dependency update review

## Candidate

- Upstream: `mastodon/mastodon@cac892c707ce0fdae3242d4b0bdbe3fdd6a92e1d`
- Subject: `Update eslint (non-major) (#40610)`
- Original disposition: `eslint_nonoverlapping_peer_contract_stage4_open`
- Changed upstream files: root `package.json`, `streaming/package.json`, and `yarn.lock`.

The upstream root package keeps ESLint 9.39.5 and updates its lint plugins and
TypeScript ESLint packages. The streaming workspace has no local counterpart.

## Local result

- Canonical FE already uses ESLint 9.39.5, `eslint-import-resolver-typescript`
  4.4.5, `eslint-plugin-formatjs` 8.1.1, and `@typescript-eslint` parser and
  plugin 8.71.0. These match or exceed the upstream versions.
- Updated the local `eslint-plugin-jsdoc` from 64.2.1 to 64.5.4, matching the
  upstream root package.
- `yarn install --immutable --mode=skip-build` passed with Node 26.12.1 and
  Yarn 4.18.1. `yarn why eslint-plugin-jsdoc` confirms 64.5.4. The manifest
  SHA256 is `9879695FE306D9D634355041EE49EE665611D7A27230B03DD3A2A72827448445`;
  the lock SHA256 is
  `4E5A989ED659C75B347241B1DD924B519B76BFF275C76F8B59F5C7D112730D42`.
- The FE `CHANGELOG.md` records this tooling update. No user-facing runtime
  behavior changed.

The FE lint suite, tests, production build, browser checks, and complete release
qualification remain pending. This candidate disposition does not claim those
gates passed.

## Disposition

`native_eslint_peer_update_jsdoc_64_5_4_implemented_release_lint_pending`

## FE scoped qualification follow-up - 2026-10-23

- Canonical FE dependency install passed with Node 26.12.1 and Yarn 4.18.1 using `yarn install --immutable --mode=skip-build`; `yarn why eslint-plugin-jsdoc` resolved 64.5.4.
- Strict ESLint, Stylelint, the i18n check, and `tsc --noEmit` each exited 0 on this dependency graph. `package.json` SHA256: `9879695FE306D9D634355041EE49EE665611D7A27230B03DD3A2A72827448445`; `yarn.lock` SHA256: `4E5A989ED659C75B347241B1DD924B519B76BFF275C76F8B59F5C7D112730D42`.
- The full FE Vitest run was interrupted without producing a summary and is not counted as a pass. Production build, browser checks, and complete release qualification remain pending.
- This supplements the concurrent owner disposition `reviewed_peer_local_lint_only`. No application runtime or federation change is claimed.
