# Upstream matrix current-head recheck

Checked 2026-10-23 22:59 UTC against `UPSTREAM_MATRIX_HEADS_2026-10-23T183604Z_AFTER_BW.csv`.

## Coverage

- The checkpoint contains 53 branch refs across 52 projects; Streams has separate `release` and `dev` refs.
- 52 refs were resolved against their current host APIs. Of those, 48 still point at the checkpoint SHA and four moved.
- The single unresolved ref is microblog.pub (`~tsileo/microblog.pub`, branch `v2`) on SourceHut. Its checkpoint SHA is `9c8693ea555d6363c8e56798df640489fa6b4f44`. The accessible mirror reports that it last synchronized on 2026-10-09, so it corroborates that SHA only through that date and does not establish the current SourceHut head. Direct SourceHut log and `.atom` requests were inaccessible or returned 404.
- Friendica addons, Pleroma, and Iceshrimp JS initially returned 404 because their hosts expose Forgejo-style APIs, not GitLab's API. Correcting the API path resolved each ref to the checkpoint SHA. WAFRN also resolved through Codeberg's API; it is not an outstanding row.

## Refs that moved

| Project | Previous SHA | Current SHA | Commit | Disposition |
| --- | --- | --- | --- | --- |
| Discourse | `7a5682410c255d3335a2049281a4ea14d51ed3df` | `eafa0d1225af9f7a1f1d077a807d055c86ce8b9d` | UX: Hide empty notification filters in the user menu | Reviewed in the current-patch pass. The full-history availability behavior is a useful FE candidate; page-local empty results are not a safe substitute. |
| Lemmy | `92e077b5586edc9aa4659481cad334988162ece9` | `9b9e1dfad183994a814ab6bf4cc2d2badc7b057a` | Upgrading diesel-async, totp, and a few more dependencies. | Reviewed in the current-patch pass. Dependency changes are Rust/Lemmy-specific; the Webmention sender removal has no local Webmention implementation to remove. |
| Misskey | `2dd2e114b72dc256bdfa0ce88a8387f5cf6bd348` | `fa478ce762a8b55ab14ed90f7b04f803a289a006` | fix: review fixes for 2026.10.1 | Reviewed in the current-patch pass. No verified direct patch was selected for this codebase. |
| Fedify | `756933d07ed00530bfadf73e176563dcdeb4a7ed` | `4648c04e91cb2911fb5dc740c887476d11db6f9c` | Merge tag `2.4.5` into main | Reviewed in the current-patch pass. The DNS-pinning SSRF mitigation is already represented by the local public-destination checks on federation HTTP paths; no duplicate change was selected. |

## Workstream boundary

The legacy commit-window ledger remains a separate task. Its row 288 Gancio proof finding is still open because the upstream inbox continues to require a valid HTTP signature. This head recheck does not count legacy rows as current-head commits or vice versa.

The block-synchronization migration remains classified as current-patch work. Its qualification and production-application state are tracked separately; this head recheck did not touch the migration, guardians, supervisors, runtime source, changelogs, or production nodes.

## Next action

Resolve the current SourceHut `v2` ref through an authoritative live source before closing the 53-ref head check. Separately, decide and implement the Discourse-style notification-filter discovery only with an all-history availability contract; do not infer permanent absence from the loaded notification page.
