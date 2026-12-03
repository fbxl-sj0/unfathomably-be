# Upstream Matrix Current-Head Review: Batch M

Date: 2026-10-23
Scope: Review of the current Hubzilla and Funkwhale head commits, recovery of the FediGroups source identity, and status of outstanding current-head qualification/access items. This is not closure of the full matrix audit.

## Hubzilla

Commit: `hubzilla/core@95a57660bf2a51077140b067067ac32973dee9c9`, `Version 11.4.2`.

Official commit: https://framagit.org/hubzilla/core/-/commit/95a57660bf2a51077140b067067ac32973dee9c9

The exact diff changes only `boot.php`'s `STD_VERSION` from `11.4.1` to `11.4.2`. No behavior or interoperability change is present to port.

## Funkwhale

Commit: `funkwhale/funkwhale@69b1926972a9719940a3523f44ad521bb2ff7911`, `Translated using Weblate (Persian)`.

Official commit: https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/69b1926972a9719940a3523f44ad521bb2ff7911

The exact API diff changes only `front/src/locales/fa_IR.json`. This is a translation update, not a behavior or federation change; copying another project's locale strings into the FE would not improve local implementation quality.

## FediGroups source identity

The GitHub URL recorded in the matrix is retired/not found. The maintainer's Gitea project page is indexed at https://git.ondrovo.com/MightyPork/group-actor and reports branch `master`, 72 commits, with head `131a59b3b365bc037d7a6eeadc0d3fb6ba542ee0`, subject `Merge branch 'update-deps'`, dated 2025-06-15 17:10:49 +02:00. This is useful source identity evidence, but not a live-ref confirmation: direct API/raw requests are intercepted by the site's Anubis bot challenge, and the exact commit page could not be fetched. Patch-level disposition remains open.

## Remaining current-head qualification/access

- Friendica `7f4568c91c65fc0ac0df75a75fc9e6696c9e3604` has a canonical BE implementation and controller regression. The focused `remote_follow_controller_test.exs` attempt stopped before assertions while compiling `:gun`: the Windows `erlang.mk` environment cannot detect its platform (`uname` missing; an isolated `uname.exe` shim still failed platform detection). No test pass is claimed.
- Iceshrimp.NET `24b98730cc438e849e4749c9eac4443c39fd7505` remains patch-unreviewed because commit, API, and raw-file routes redirect to sign-in. The subject alone is insufficient to approve or reproduce the Docker change.
- FediGroups patch review remains open as described above.

No product code, product changelog, FE artifact, test result, or live deployment changed in this batch. Continue the historical exact-SHA reconciliation and obtain accessible primary patch evidence before closing the three open items.