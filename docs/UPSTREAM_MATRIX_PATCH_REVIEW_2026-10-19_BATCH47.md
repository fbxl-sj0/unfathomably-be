# Upstream Matrix Patch Review, 2026-10-19, Batch 47

## Scope

This batch patch-reviewed recent behavior changes from Misskey, WriteFreely,
NeoDB, and WordPress ActivityPub. It is a continuation, not a completion claim
for the 52 execution lanes or the 53-row source census.

## Findings

- Misskey `6deef71938573db9f3747ad67fc44fbd83865586` replaces archive creation
  and extraction helpers with explicit relative-path validation, rejection of
  non-regular inputs, and sequential bounded ZIP writing. The local
  `Pleroma.SafeZip` already enforces safe paths, entry types, entry count, and
  expanded-size limits for emoji packs, but `Pleroma.Frontend.unzip/2` bypassed
  those controls, expanded the archive into memory, and wrote each entry under
  the destination without validating its path. Frontend installation now uses
  `SafeZip` in a unique staging directory and replaces the prior bundle only
  after successful extraction. Added regressions for traversal, malformed ZIP
  preservation, and valid nested bundles.
- WriteFreely `b7f9d20cdd878c2c19ae5900200db1e5e4fa6f89` rejects IPv6
  transition-address destinations that can conceal private IPv4 endpoints and
  checks the connected address. The BE already rejects 6to4, Teredo, and the
  relevant NAT64 ranges outright; the HTTP adapters resolve and pin the
  selected destination. No additional transition-address code was copied.
- NeoDB `46d9c4251f98cd04ccf616518190903d54bcae9f` parses a timestamp cursor
  before passing it to the podcast episode ORM query, avoiding a malformed
  `last` value becoming a server error. No equivalent date-based podcast
  endpoint or cursor exists in the local BE; current timeline cursors are
  Activity/Mastodon identifiers, so this endpoint-specific fallback was not
  transplanted.
- WordPress ActivityPub `dc3aa666763d8aefdd6a0fe185066c83a3e4a7b1` builds an
  excerpt after WordPress content filters and honors its `<!--more-->` and
  Details-block semantics. Those hooks and block formats have no direct local
  equivalent; ActivityPub summaries in the BE carry user-authored warning or
  object-specific data rather than a WordPress-generated excerpt. No summary
  rewrite was selected.

## Qualification and remaining scope

The new frontend archive regression file has not yet been run in the full Mix
test environment. No FE file or live service was changed in this batch. The
remaining matrix lanes and current-head refresh accounting remain open.
