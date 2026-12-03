# Upstream Matrix Source Refresh - 2026-10-19, Batch 6

## Scope

This batch refreshes three source-census lanes whose current history was not
present in the October 19 current-head table. A source-head screen is distinct
from patch-level review, and these lanes do not reconcile the whole-matrix
numerator while earlier refresh batches still overlap.

## Vervis

- Canonical source: `forgefed/vervis` on Codeberg.
- Official commit API head: `08ce4d8018a88d85618cde70a524dc5a2b3bb567`,
  dated 2025-06-18. The latest ten entries exposed no newer commits, so there
  are no Oct. 12-19 commits to port.
- No code change selected. This is a dormant source-head observation, not a
  claim that Vervis's historical federation patches have all been reviewed.

## Castling.club

- Canonical source: `stephank/castling.club`, branch `main`.
- GitHub's public commits Atom feed reports head
  `9425d14be5c78941fbb4d5efecda6ee4dff34eb9` at 2026-06-09. The head and
  adjacent commit are dependency-upgrade merges; there are no Oct. 12-19
  commits in the feed.
- The GitHub REST API returned 403 in this environment; the public Atom feed
  supplied the read-only history evidence. No code change selected. This does
  not qualify the chess workflow itself, which requires separate product and
  federation testing.

## Iceshrimp.NET

- Canonical source: `iceshrimp/Iceshrimp.NET` on iceshrimp.dev, branch `dev`.
- Official commit feed head: `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9`,
  dated 2026-10-17. Seven commits landed Oct. 15-17: client wording,
  dotNetRdf/ImageSharp/framework dependency updates, a dependency rollback for
  framework compatibility, and correction of an ImageSharp vulnerability
  warning. These are .NET/runtime-specific and expose no transferable
  ActivityPub behavior change for the Elixir/TypeScript stack.
- Commit detail endpoints redirected to the repository sign-in page, so this
  is a subject-level screen of the seven in-window commits, not a patch-level
  review. No dependency or source change was selected. Do not describe the
  restricted diffs as fully audited.

## Accounting

- Newly refreshed source heads in this batch: 3 of the 52 mapped repositories.
- The previous source-head totals conflict: the durable ledger recorded 28/52,
  while a later handoff recorded 32/52 before the subsequent continuation.
  Keep cumulative coverage unreconciled until those per-lane records are
  deduplicated by repository and SHA. FediGroups remains a behavior-only lane,
  not a 53rd source repository.
- No BE/FE application behavior or release changelog changed in this batch.
