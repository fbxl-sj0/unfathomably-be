# Bonfire current-head patch review

Baseline: `83910578d155566bd6f57689cbe4c0bd0b29ae9b` (previously reviewed).
Current head: `f4ca45e269a9c73da04a7120bc77f6fdfb0b2dcc` on `main`, 2026-10-22.
Range: nine commits, 23 changed files.

## Commit range

- `8fd45ef78c2798f5289e4f5574b52d7b81ea9f4a` - `up`
- `cd5608a013b32adee03b7ae06343ebeede72e8cf` - `tests`
- `8dc01c5b3f75081187649cbcb98058a4b0c5ad0e` - Update mix.lock
- `e78d815a99e22bda586b004d39eb1e46f2c65dda` - `rel`
- `2cebda01f2504326b6cb5b53133a391974f57d94` - `locales`
- `9b889b9e38fc3d6bbc8af4cf05bd5f839431a9da` - `up`
- `3b1a00992a80ba61f28f4423c0cc9911f21f364c` - avoid postgres tuning clobber
- `9edc28a15a20c1547c186d14d5606bd17863dbe3` - Update mix.lock
- `f4ca45e269a9c73da04a7120bc77f6fdfb0b2dcc` - Automated changelog update (#2447)

## Dispositions

- Ported the upload-serving security lesson. Bonfire sets a sandbox CSP on its
  Nginx-served upload path because it bypasses application middleware. The
  optional direct-media Nginx example here now does the same, and the normal
  `UploadedMedia` response uses the same restrictive policy. Regression
  assertions cover the application response header.
- Did not copy Bonfire's PostgreSQL tuning scripts. Their deployment owns a
  bundled PostgreSQL container and generates a separate config file because
  Bonfire's `ALTER SYSTEM RESET` otherwise erases its generated settings.
  Unfathomably uses external HA PostgreSQL; blindly importing its RAM,
  `work_mem`, autovacuum, and version-dependent defaults would be unsafe.
- Dependency lock updates, release metadata, localization, generated
  changelog, and Bonfire-specific CI changes have no direct product-code port
  in this range.

## Local changes

- `lib/pleroma/web/plugs/uploaded_media.ex`
- `test/pleroma/web/plugs/uploaded_media_plug_test.exs`
- `installation/pleroma.nginx`
- `CHANGELOG.md`

Tests and deployment were not run as part of this review step.

## References

- [Bonfire current head](https://github.com/bonfire-networks/bonfire-app/commit/f4ca45e269a9c73da04a7120bc77f6fdfb0b2dcc)
- [Bonfire deploy guidance for upload CSP](https://github.com/bonfire-networks/bonfire-app/blob/main/docs/DEPLOY.md)
