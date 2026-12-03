# Upstream matrix patch review, 2026-10-19, batch 48

This batch records patch-level review of current upstream changes. It does not
claim completion of the full matrix audit.

## NodeBB

- Reviewed [`740511cf0d30`](https://github.com/NodeBB/NodeBB/commit/740511cf0d30),
  which fixed loss of custom emoji metadata when an ActivityPub Note's `tag`
  property is one Emoji object rather than an array.
- Unfathomably's Note validator already normalizes a singleton tag object to a
  one-element list before `Transmogrifier.fix_emoji/1` processes it. The
  Hashtag shape already had a regression test; this batch adds the corresponding
  Emoji assertion for the derived `emoji` metadata. No runtime behavior change
  was needed.

## Hollo

- Reviewed the current server-adapter work in
  [`e1523e6f9971`](https://github.com/fedify-dev/hollo/commit/e1523e6f9971) and
  its static-file follow-up
  [`42bd8b435dd1`](https://github.com/fedify-dev/hollo/commit/42bd8b435dd1).
- The changes add bounded graceful shutdown, reduce buffering in Hollo's
  Node-based HTTP adapter, validate proxy-derived host/protocol values, and
  harden dynamic filesystem static serving against hidden paths and escaping
  symlinks.
- These are not a direct adapter transplant. Unfathomably uses Plug/Cowboy;
  inbox JSON has a 16 MB read cap, general request parsing is bounded by the
  configured upload limit, and multipart uploads use Plug's multipart parser.
  The endpoint serves a fixed allowlist of packaged static assets rather than
  exposing a user-controlled filesystem tree, and BE code does not derive its
  public origin from forwarded host/protocol headers. The server-lifecycle
  shutdown detail remains a separate Plug/Cowboy-specific review item; this
  upstream commit alone did not establish a safe replacement policy.

## Reconciliation and qualification

- Owncast source identity is reconciled to the canonical v0.3.0 repository.
  The earlier 0.25 label referred to v0.2.5 history, not a second current
  source tree.
- The current census remains 52 behavior lanes and 53 source entries, with the
  hosted FediGroups source mapping unresolved. Refreshed-head counts remain
  unreconciled; this batch does not claim all matrix heads are current.
- The focused validator test has been added but is not qualified. The first
  Windows invocation split this checkout's path at spaces and caused recursive
  `erlang.mk` calls; that test process tree was terminated without touching an
  unrelated FreeBASIC build. A retry through a temporary drive mapping reached
  dependency compilation, then stopped because `:majic` requires the POSIX
  header `arpa/inet.h`, which is absent from this Windows toolchain. ExUnit did
  not start. The earlier frontend archive-safety test also remains unqualified
  because its `:gun` build could not find `uname`; no deployment was made.
