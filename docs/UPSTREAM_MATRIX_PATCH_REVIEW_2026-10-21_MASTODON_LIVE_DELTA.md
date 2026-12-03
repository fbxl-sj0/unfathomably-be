# Mastodon live-head delta - 2026-10-21

## Refreshed branch head

- Repository: `mastodon/mastodon`, branch `main`.
- The live GitHub API returned `27ecbb008640d06fe028d45efca7d6c11279c417`,
  dated 2026-10-21 14:10 UTC.
- Compared with the prior matrix snapshot at
  `4f6c5afd1d7e71437ba50a3e4ef2c620987acc0d`, the branch is five commits
  ahead: `caef1b44416e6ae0ffd91cff10b3d37359178402`,
  `bd1be00d5ad292352b19462ff549ace4971300c6`,
  `a7e88534b8b392029730670f4374155bfeb855ff`,
  `56c2f5ed2bda2aab316d05acf4d58948a58f97fa`, and the current head.

## Patch dispositions

- `caef1b44416e6ae0ffd91cff10b3d37359178402` avoids the discard prompt when
  the composer still contains only its prefilled text. The FE already compares
  text with its saved `initialText` baseline and separately checks spoiler,
  attachment, and poll state; no duplicate change was needed.
- `bd1be00d5ad292352b19462ff549ace4971300c6` changes generated artifact-action
  PR titles only; no application behavior to port.
- `a7e88534b8b392029730670f4374155bfeb855ff` restores the Media only control
  in the Fediverse-feed column header. Public and remote timelines already had
  the filter, and the local timeline already applied its saved setting to API
  paging and streaming but hid its column header and had no visible control.
  Added the filter toolbar to the local timeline, persisting the existing
  `community.other.onlyMedia` setting.
- `56c2f5ed2bda2aab316d05acf4d58948a58f97fa` adds a discovery/search column to
  Mastodon's advanced multi-column deck and adjusts its responsive visibility.
  The FE already provides dedicated Worlds search and native discovery
  workflows; this deck-specific global panel has no direct equivalent to port.
- `27ecbb008640d06fe028d45efca7d6c11279c417` changes Renovate rule ordering
  and removes an unnecessary dependency-group suffix; no product behavior.

## Local change and qualification

- Updated `src/features/home-timeline/community-timeline.tsx` and added
  `src/features/home-timeline/community-timeline.test.tsx` in the canonical FE.
- The focused Vitest test passed: 1 file, 1 test.
- Updated the FE Unreleased changelog. No BE runtime change, full suite, lint,
  production build, synchronization, or deployment is claimed in this note.
