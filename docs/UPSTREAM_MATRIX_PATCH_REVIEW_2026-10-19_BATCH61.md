# Upstream matrix patch review, 2026-10-19, batch 61

## Misskey ZIP export hardening follow-up

Source commit: [6deef71938573db9f3747ad67fc44fbd83865586](https://github.com/misskey-dev/misskey/commit/6deef71938573db9f3747ad67fc44fbd83865586).

Misskey's custom-emoji ZIP writer validates portable entry names, refuses
symlink inputs and destinations, accepts regular files only, and writes entries
sequentially. Unfathomably already bounds and validates ZIP extraction, but its
creation path relied on `File.stat/1`, which follows a symlink, and its shared
path check did not reject backslash separators, Windows drive prefixes, or
control bytes.

The BE now rejects those portable-name hazards, checks each source path
component with `File.lstat/1`, and refuses an existing non-regular ZIP
destination. Regression cases cover Windows-style names, control bytes, file
and directory symlinks, and preservation of a symlink target. This is an
application-side hardening rather than a port of Misskey's Node.js writer.

The Erlang `:zip.zip/3` writer still accepts pathnames and opens them itself;
these preflight checks cannot eliminate a same-user time-of-check/time-of-use
race. The BE callers use application-managed temporary/staging paths. A
descriptor-based writer would be a separate portability-sensitive change and
is not claimed by this batch.

## Batch disposition

- New BE source change: portable ZIP-name checks and symlink-aware source and
  destination preflight.
- New regression coverage was added but not run in this batch.
- No deployment or database change.
- The Iceshrimp JS security patch remains unreviewed because its official
  Forgejo patch endpoint redirects to sign-in. Do not infer its behavior from
  the commit subject.
- Matrix-wide current-head reconciliation remains incomplete; batches 58-60
  plus this follow-up do not establish completion for all mapped repositories.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH61.md -->
