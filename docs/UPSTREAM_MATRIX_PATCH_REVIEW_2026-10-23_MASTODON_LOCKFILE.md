# Native API/UI Mastodon lockfile revalidation

Date: 2026-10-23

## Upstream change

Reviewed `mastodon/mastodon@0af05603bbdef4ed2f50ac1da3bf05bd007c8b7a` ("Lock file maintenance (#40723)"). Its complete primary diff is limited to `yarn.lock`; the saved diff SHA256 is `A2882AA2DFAF567747CC94BDCEC2D6BD1B71B0574731F3A3A201E0A262DDCA0B`.

The native FE lock had compatible older resolutions for eight remaining transitive packages. They were refreshed without changing `package.json`:

| Package | Previous local resolution | Current resolution |
| --- | --- | --- |
| `@exodus/bytes` | 1.15.1 | 1.16.0 |
| `ansi-regex` | 6.2.2 | 6.4.0 |
| `bundle-name` | 4.1.0 | 4.1.1 |
| `regenerate-unicode-properties` | 10.2.2 | 10.3.0 |
| `tldts` | 7.4.3 | 7.4.18 |
| `tldts-core` | 7.4.3 | 7.4.18 |
| `unicorn-magic` | 0.4.0 | 0.4.1 |
| `yargs` | 18.1.0 | 18.2.0 |

The `tldts` pair resolves above the upstream 7.4.16 versions while staying within the FE owners' ranges. `yarn why` confirms these are transitive DOM, test, or build-tool dependencies: `@exodus/bytes` is reached through the HTML encoding and jsdom path; `tldts` through `tough-cookie`; and the remaining packages through formatting, browser-name, Unicode-regex, globbing, or CLI tooling. No application dependency was added.

Current FE input hashes are `yarn.lock` SHA256 `5D1AC73175E4D19E1E4120DB4D6557BEF63BC8E46608C00B0902F57F84BFA056` and unchanged `package.json` SHA256 `9879695FE306D9D634355041EE49EE665611D7A27230B03DD3A2A72827448445`.

## Scoped qualification

- Yarn 4.18.1 immutable install passed with `--immutable --mode=skip-build`; the lock hash was unchanged.
- `yarn run test:federation --maxWorkers=2` passed 8 files and 70 tests. Vitest created jsdom for all eight files.
- The two cases reported as failures by the broad parallel `test:run` both passed in a two-worker rerun: 2 files and 9 tests passed. The broad run ended nonzero and its final counts were not retained by the PowerShell wrapper, so it is not recorded as a full-suite pass.
- Vite 8.3.2 production build passed in an isolated output directory, producing 1,982 files totaling 47,034,915 bytes. The built `index.html` SHA256 is `DD26FA34B7DB18D76837020A6E361E30D55421A17AD3FD2C849FB13C9712343D`. The complete output manifest SHA256 is `97653FCB6B327B3ED6F449927A2E7C7B00087639766E86E1885E335D5EC49337`.

Receipt SHA256 is `17DA1062D949369EAB783039FA0F42B66AA74C93DA21F2D355F04B76F4B5AC8E` (`E:\codex-state\unfathomably-mastodon-dom-deps-20261023\qualification-receipt.json`). The artifact manifest is `E:\codex-state\unfathomably-mastodon-dom-deps-20261023\fe-build.sha256`.

## Disposition

The compatible lock refresh and scoped FE qualification resolve this row's open dependency-owner assessment. Disposition: `native_mastodon_shared_dom_lockfile_current_source_scoped_qualified_release_pending`.

Full FE strict qualification, the complete browser checks, dependency audit, cross-project release qualification, changelog synchronization, and live HA rollout remain open. This review does not claim that the broad FE suite or a browser soak passed.
