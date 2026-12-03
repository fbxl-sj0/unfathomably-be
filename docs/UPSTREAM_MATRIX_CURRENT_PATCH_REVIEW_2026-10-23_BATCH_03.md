# Current matrix patch review, Funkwhale, 2026-10-23

## Review boundary

- Repository: `funkwhale/funkwhale`, branch `develop`.
- Previously reviewed source SHA: `3d2c8aa895b001f57baabf20d59c37b4cb153c35`.
- Public GitLab API head: `69b1926972a9719940a3523f44ad521bb2ff7911`, committed
  2026-10-22 15:16:32Z.
- Legacy Native API/UI ledger remains a separate task at 1,376 dispositioned /
  36 open / 1,412 total, as recorded through Batch AJ.
- Current project-head coverage advances from 13 of 51 to 14 of 51 fully
  reviewed refs; 37 remain. This is not additive to the commit count below.
- The official compare endpoint reports 14 commits between those SHAs. They
  are reviewed below as one exact range; translation and release commits remain
  distinct commit dispositions. Funkwhale was already at
  `69b1926972a9719940a3523f44ad521bb2ff7911` in the saved 2026-10-23 02:03Z
  snapshot, so this 14-commit review is not blindly added to the provisional
  46-commit cohort. Refresh all refs and join exact SHAs before changing the
  aggregate current-patch count.

## Commit dispositions

- `38d3679aefe45efb68adf97831fb0ea3d1675663`: adds Docker's embedded DNS
  resolver to Funkwhale's bundled Nginx so S3-backed Subsonic URLs resolve.
  This deployment-specific Nginx configuration has no direct owner in the
  Elixir service behind Caddy; no port selected.
- `8645f6825197f93574ae12751e42fcc0762882f2`,
  `7753b5dfb010799344eaeba801a63e961cb5ac44`,
  `68fe585d527358148295adfb0558d67d9830ae2a`,
  `5a324385ba0007e262ee982b742004908f68d4b0`,
  `09016b286c5ef876d1615b403783d4a8f7afa963`, and
  `69b1926972a9719940a3523f44ad521bb2ff7911`: translation-only Weblate updates
  to Persian or French locale files. No behavior to port.
- `6a7835ff6b848d99fb69f0cdb7e99d2a89029bff`: fixes text-overflow fading at
  the inline end for Funkwhale's input component. The FE input-affix review
  found no equivalent animated fade defect; no CSS rewrite selected.
- `767d145b8ce2e312facbd2e742e1f79b63ff411e`: adds private, revocable,
  expiring share links for audio objects and a public playback path. This is a
  potentially useful Worlds/Music product feature, not a narrow compatibility
  fix. Do not transplant wholesale: it spans storage, permissions, stream
  authorization, token transport, and UI; the patch's middleware and permission
  class also refer to different request attribute names. A local feature needs
  its own threat model, leakage controls, and end-to-end workflow before
  implementation.
- `1d1f73cbcafc40657b150f743c2fac8200d7a535`: generated changelog text about a
  Mastodon account link; no runtime behavior.
- `0de59641b38524e9ce95ba0a9f41297e990f620e`: updates only
  `api/poetry.lock`. The Python dependency graph has no direct owner in this
  Elixir backend; do not transplant package pins across ecosystems.
- `cf59a66aec5071d6fbc7a2fd379792f84e3b8b62`: validates requested OAuth
  application scopes against the registering user's permissions and removes
  legacy non-superuser applications with administrative scopes. The local BE
  already enforces active-staff scope restrictions when issuing authorization
  tokens, but public app registration did not enforce the same boundary. The
  new registration guard closes that gap. The data-deletion migration is not
  copied; no evidence justifies deleting existing local applications, and
  token issuance already rechecks the consenting user's current role.
- `f10a9e72e7b074a4be3e6d407118a04b3d5859f2` and
  `cbf9c8d8c083298cede4aca8856b5075879fb6c7`: release version, generated
  schema/changelog metadata, and a pointer to the input-overflow-fade change;
  no additional runtime behavior beyond the commits listed above.

## Local implementation

- `Pleroma.Web.MastodonAPI.AppController.create/2` now validates requested
  scopes against the request's current active-staff identity before creating an
  application. Ordinary scopes and the existing default `read` registration
  remain unchanged.
- Added controller coverage proving anonymous and ordinary-user requests for
  `admin:read` are rejected without creating apps, while an active administrator
  may register the scope.
- Updated both backend changelogs. No FE or live-node change was needed for this
  backend security boundary.
- `mix format --check-formatted` passed for the two touched Elixir files.
- The focused test files did not execute. The normal Mix check stopped because
  the existing `deps/eblurhash` checkout does not match `mix.lock`. With
  `--no-deps-check`, Windows `erlang.mk` still split the working directory at
  `soapbox and rebased` while compiling `gun`; no ExUnit cases ran.
- Midcom's pinned SSH identity was valid, but no Unfathomably checkout or Mix
  executable was present in the searched locations. WSL is not installed.
  The E: volume had about 7.3 GB free, so no further compile/cache duplication
  was attempted. Qualification remains open; no test pass is claimed.

## Primary upstream evidence

- Official branch commit API:
  https://dev.funkwhale.audio/api/v4/projects/funkwhale%2Ffunkwhale/repository/commits?ref_name=develop&per_page=12
- Official compare API:
  https://dev.funkwhale.audio/api/v4/projects/funkwhale%2Ffunkwhale/repository/compare?from=3d2c8aa895b001f57baabf20d59c37b4cb153c35&to=69b1926972a9719940a3523f44ad521bb2ff7911&straight=true
- OAuth scope patch:
  https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/cf59a66aec5071d6fbc7a2fd379792f84e3b8b62
- Share-link patch:
  https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/767d145b8ce2e312facbd2e742e1f79b63ff411e
