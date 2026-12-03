# snac2 patch review - 2026-10-19

## Source and review boundary

- Canonical repository: `grunfink/snac2`, branch `master`.
- Refreshed head: `0c4f33b24c41fe38a5fb8ace5f72faac36577590`, observed on 2026-10-17.
- Review window: 2026-10-12 through 2026-10-19 UTC.
- Seven commits were present in the window. File lists came from Codeberg's
  commit API; source changes were compared at the pinned commit and parent.

## Reviewed commits and disposition

| Commit | Finding | Disposition |
| --- | --- | --- |
| `0c4f33b24c41fe38a5fb8ace5f72faac36577590` | Release notes update. | Documentation-only. |
| `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` | Adds `quoteUri` and `quoteUrl` when the author uses the `RE: URL` form to quote their own post. | No port needed. Unfathomably's native quote path already allows self-quotes; BE tests cover same-author quote creation and author quote policy. |
| `ace71f90ce60f09d1ccdaaa7c5c48dda90fd1acc` | Release notes update. | Documentation-only. |
| `49c0e102337bf18c79c152ad20902586ab4005b9` | Corrects `fseek(f, SEEK_SET, 0)` to `fseek(f, 0, SEEK_SET)` in the ascending index scan. | Correct C stdio argument order; Unfathomably has no equivalent C index reader to patch. |
| `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` | Reads poll choice indices with `xs_number_get_l` instead of treating an `xs` JSON number as a C string with `atoi`. | No port needed. Unfathomably casts Mastodon vote choices through the OpenAPI schema as integers and validates their indices before building Answer activities. |
| `d6eb941de0e4bd85691a5ec25ec6f226512fee28` | Releases snac2 version 2.96. | Version metadata only. |
| `e12ddf5471dedf420e6f2b48f36f4f74a4d83387` | Release notes update. | Documentation-only. |

## Result

All seven commits in this window have patch-level dispositions. The quote and
poll behaviors are already covered locally; the remaining fixes are specific
to snac2's C implementation or release documentation. No Unfathomably source,
product changelog, or deployment change was justified. This closes the snac2
patch-review item for this window, not the wider federation matrix audit.
