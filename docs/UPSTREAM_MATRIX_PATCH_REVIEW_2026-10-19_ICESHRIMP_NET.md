# Iceshrimp.NET patch review - 2026-10-19

## Source and review boundary

- Canonical repository: `iceshrimp/iceshrimp.net`, default branch `dev`.
- Refreshed head: `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9`, observed on 2026-10-17.
- Review window: 2026-10-12 through 2026-10-19 UTC.
- Seven commits were present in the window. The official Forgejo commit list and
  file-content API at each commit and parent were used because commit-detail and
  patch pages redirected to login.

## Reviewed commits and disposition

| Commit | Finding | Disposition |
| --- | --- | --- |
| `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9` | Clarifies the English and French client-update warning strings. | Iceshrimp localization only; no equivalent string change needed. |
| `b4d165dbc3c9278e7d29bb9876166b732a61c0d5` | Updates `dotNetRdf.Core` from `3.5.3-iceshrimp` to `3.5.4-iceshrimp`. | .NET dependency maintenance; not portable to the Elixir stack. |
| `f62d6926b000f1500de17d2bca10747e6a2bdd2c` | Migrates ImageSharp and ImageSharp.Drawing APIs, updates their versions, and adds the required OSS license key. The identicon helper retains its RGB palette and fill operations while adapting to the new drawing API. | Library-specific migration; no avatar or media behavior change to port. |
| `b534d18807341ea884f4cf8cd14c8ccb4f592a46` | Reverts Microsoft Build packages that required a .NET 11 release candidate. | Iceshrimp build-toolchain constraint; no local equivalent. |
| `5f1165d91818095e8b3d8fa5bad1c63641301212` | Updates package references across backend, frontend, build, and test projects. | .NET dependency maintenance; no matching package-level port. |
| `ab42cbc2e585b235f7d320d86b54489de22a1631` | Suppresses six specific ImageSharp v3 advisories that Iceshrimp reports as fixed by backports in its package line. | The transferable security principle is to suppress only individually evidenced advisories, never a package or scanner broadly. No corresponding false-positive advisory was identified in this source slice, so no local suppression was added. |
| `8a7f12d960358446ec5a8c27b91f99c56b919b93` | Updates .NET 10 packages and Iceshrimp's ImageSharp dependency. | Stack-specific dependency maintenance; no source behavior to port. |

## Result

All seven commits in the refreshed window have patch-level dispositions. No
Unfathomably BE or FE change is justified by this slice, so no product changelog
entry or deployment was made. This closes the Iceshrimp.NET patch-review item;
it does not imply completion of the wider federation matrix audit.
