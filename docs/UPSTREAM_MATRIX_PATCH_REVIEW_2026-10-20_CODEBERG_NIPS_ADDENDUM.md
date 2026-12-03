# Upstream matrix review addendum: Codeberg and NIP-01

## Patch dispositions

- Mitra `10c06f787a4ebe5574985d8c09c76fd3b0221941` changes `software.name` to `mastodon` only when the requester has a Gitea User-Agent. This works around Forgejo's narrow ForgeFed NodeInfo validation list, but makes the same server report different software identities to different clients. Do not port this behavior. Keep software identity stable and determine any request-specific compatibility from declared capabilities or protocol behavior.
- Forgejo `fed38e6b9f7aff2e27e6c58696c4ef878b9b385c` retries Unix-socket permission changes with `os.Chmod` when the listener file handle cannot change socket permissions. The commit is scoped to a macOS listener issue and has no direct applicability to our Linux/Cowboy BE runtime.
- NIP-01 `0b5532c0355ab27f447e071a93c09cf3a2b4aad5` clarifies that empty filter lists match no events and says clients SHOULD NOT send them. This is a specification wording change, not a code patch. Audit our Nostr subscription builders for empty `ids`, `authors`, `kinds`, and tag lists before changing behavior.
- Gancio `f5fab326ead2826a669f4a5b37a2f8ca5510a610` remains unreviewed at patch level. Framagit returned its Anubis challenge page for the patch URL and a 404 for the attempted public API route; do not infer the diff from the commit subject.

## Test-environment evidence

- The first focused BE test invocation stopped because `uname` was not on the Windows PATH while the `gun` dependency invoked Erlang.mk.
- Adding Git's Unix tools exposed a second issue: GNU make split the working directory `E:\soapbox and rebased\unfathomably-be` at its spaces and recursively emitted circular-dependency warnings. That process was interrupted and a follow-up poll confirmed termination.
- A third, bounded attempt from a temporary no-space `Z:` mapping passed the path issue but failed compiling the existing `majic` dependency because this native Windows toolchain has no POSIX `arpa/inet.h`. The command exited with status 1, and the temporary mapping was removed.
- The test result is **not run / not qualified**. Do not retry on this host without a suitable POSIX C toolchain; WSL is not installed. No clean build, dependency replacement, or source workaround was attempted.

## Remaining matrix work

- Keep the 52-lane denominator: 51 source-backed repositories plus one behavior-only lane.
- The workload snapshot still records 1,412 unreconciled commit rows across 33 streams. These current-head dispositions have not been matched to row IDs, so the historical count remains unchanged.
- The 206 API/UI entries are stale review markers, not confirmed bugs; they need source/runtime revalidation.
- The prior current-head tally is 50/51. Pleroma's official repository confirms head `687fa6e1b2`; microblog.pub remains difficult to refresh because SourceHut returns HTTP 418 to the direct log request.
- Next implementation candidates are first-class BookWyrm Series/SeriesBook navigation and any concrete empty-filter defect found in our Nostr builders. Neither is implemented by this addendum.

## Primary sources

- [Mitra NodeInfo workaround](https://codeberg.org/silverpill/mitra/commit/10c06f787a4ebe5574985d8c09c76fd3b0221941)
- [Forgejo macOS Unix listener fix](https://codeberg.org/forgejo/forgejo/commit/fed38e6b9f7aff2e27e6c58696c4ef878b9b385c)
- [NIP-01 empty-list clarification](https://github.com/nostr-protocol/nips/commit/0b5532c0355ab27f447e071a93c09cf3a2b4aad5)
- [Gancio head under review](https://framagit.org/gancio/gancio/-/commit/f5fab326ead2826a669f4a5b37a2f8ca5510a610)
