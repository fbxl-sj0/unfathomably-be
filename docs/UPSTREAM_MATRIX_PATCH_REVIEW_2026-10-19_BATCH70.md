# Upstream matrix patch review, batch 70

Date: 2026-10-19

This continuation records current-source checks and closes stale dispositions.
It is not a completion report for the 52-repository audit.

## Akkoma

The official Git remote currently points `develop` at
`a69f0b9e328dd6c12bf4a308892041035408d03a`. The merge contains one first-parent
change in `.woodpecker/publish.yml`: it removes the Debian Bullseye release
matrix entry because that Debian version is end-of-life. This affects which
release artifacts Akkoma builds, not federation or application behavior. No
Unfathomably source change is justified.

## Iceshrimp.NET

The official `dev` head is `5ef5368e11af8dfe766d02bcaad3a117d85f8fe9`, which
is already present in the patch-review reference index. The `feee759...`
`secureMode` change was reviewed at patch level in the continuation: it removes
the optional mode rather than adding a capability Unfathomably lacks. Our
authorized-fetch configuration already distinguishes strict, essential, and
disabled modes, and signed/private responses already receive private cache
handling. The prior Batch 69 statement that this patch was unreviewed is stale
and is superseded by this disposition. No blanket mode removal or cache change
is selected.

## Misskey

The current `misskey-dev/misskey` head remains
`70ac647faa6e131ed75bc54183c63914fc69d7e6`. Commit
`6deef71938573db9f3747ad67fc44fbd83865586` replaces the custom-emoji export's
ZIP package with a dedicated writer. It validates archive entry names, streams
only regular files, refuses final-component symlinks for input and output,
requires sequential writes, awaits metadata completion, and cleans temporary
files on both success and failure.

The canonical `Pleroma.SafeZip` path already validates relative entry paths,
checks source path components and destination type, and rejects symlinks and
non-regular sources. The remaining distinction is descriptor-level no-follow
opening: OTP's `zip:zip/3` consumes path-based file entries (or complete
binaries), not already-open file handles. Buffering whole media files to
approximate the Misskey writer would add unbounded memory use. No safe,
bounded-memory port is selected in this batch; the check-then-open race remains
a local-filesystem hardening follow-up, with no remote path to exploit it
established here.

## Owncast reconciliation

The version question is closed: Owncast v0.3.0 is the audit target and v0.2.5
is its predecessor. “0.25” was mistaken shorthand, not a competing source.
The existing v0.3.0 source and matching harness remain authoritative.

## Result and remaining scope

- These reviews selected no BE or FE product-code change.
- No tests, build, deployment, or runtime qualification were run.
- The 52 source-backed repository audit remains in progress; this report does
  not claim a complete latest-head or patch-level sweep.
- Continue with the remaining source-backed lanes and investigate the SafeZip
  descriptor race only with a design that preserves bounded memory and current
  archive behavior.

Primary sources:

- [Akkoma current commit](https://akkoma.dev/AkkomaGang/akkoma/commit/a69f0b9e328dd6c12bf4a308892041035408d03a)
- [Iceshrimp.NET reviewed commit](https://iceshrimp.dev/iceshrimp/Iceshrimp.NET/commit/feee759dc4e8b54c96917a82da654589f490c5cb)
- [Iceshrimp.NET current head](https://iceshrimp.dev/iceshrimp/Iceshrimp.NET/commit/5ef5368e11af8dfe766d02bcaad3a117d85f8fe9)
- [Misskey archive-writer commit](https://github.com/misskey-dev/misskey/commit/6deef71938573db9f3747ad67fc44fbd83865586)
- [Erlang `zip` API](https://www.erlang.org/doc/apps/stdlib/zip.html)
