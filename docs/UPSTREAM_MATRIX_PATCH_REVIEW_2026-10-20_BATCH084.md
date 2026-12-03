# Upstream matrix patch review: streaming bounds

Date: 2026-10-20

## Scope and counts

- Matrix scope remains 52 behavior lanes, 51 repository-backed.
- Latest source heads are resolved for all 51 active repository rows.
- microblog.pub's official `refs/heads/v2` HEAD was confirmed as
  `9c8693ea555d6363c8e56798df640489fa6b4f44` through SourceHut's public Git
  transport. GraphQL required authentication, and no mirror was substituted.
- This pass inspected seven latest-head patches or complete diffs: Misskey,
  Mastodon, Ghost ActivityPub, Gancio, NeoDB, NodeBB, and PeerTube. One change
  was implemented; the remaining six were classified as covered or not directly
  applicable. This is not a claim that all 51 latest heads are patch-reviewed.

## Misskey streaming hardening

- Commit: `8802b29c1336a29c39dfcdd98a1045b9bdef36e6`.
- The upstream change combines a per-connection buffered-byte limit with
  payload bounds, connection accounting, and reuse of muted-instance sets.
- Unfathomably already bounds queued WebSocket message count, but count alone
  cannot constrain one very large rendered ActivityPub status.
- Ported the narrow compatible safeguard: reject a serialized outgoing frame
  larger than 8 MiB before handing it to Phoenix transport, and emit a warning
  without logging its contents. This is a per-frame bound, not a claim of a
  complete byte-accounting cap on Phoenix's transport buffer.
- Added boundary tests without database fixtures or socket side effects.
- Qualification: 2 isolated ExUnit tests passed; Elixir parsed the helper,
  handler, and test file; scoped `mix format --check-formatted` passed. Full Mix
  integration was not run because the known Windows `:majic` native-link issue
  blocks test startup before ExUnit.

## Reviewed without a corresponding port

- Mastodon `a556c5154969ea2569b8d5a650d64e8347abd2eb`: its status redesign
  includes long-text wrapping. Both Unfathomably status content components
  already use `break-words`; the redesign's pinned badge and header composition
  are not a direct component-level match.
- Ghost ActivityPub `ac4c9df2dbacd126de147fa3d0ee8f2fb738d9a3`: its post-delete
  endpoint stopped serializing internal exception objects to the response.
  Unfathomably's ActivityPub C2S catch-all already responds with a generic error
  string, but that is not the same REST delete path. No broad error-response
  change was made on this evidence alone.
- Gancio `f5fab326ead2826a669f4a5b37a2f8ca5510a610`: private event metadata is
  intended for plugin/API synchronization state and is explicitly excluded
  from public UI, export, and federation. A general metadata API would add
  surface without a demonstrated Unfathomably workflow need.
- NeoDB `7c834971285b2cd243ae68ef6ccda018e267289b`: source-specific personal
  recommendations and dismissed-item handling have no matching personalized
  recommendation endpoint here. Its dynamic page-size correction also has no
  demonstrated equivalent pagination defect in the examined local paths.
- NodeBB `73334d7bbee9e262e6eb030b8c8397023589e3e8`: applies configured guest
  defaults in its administrative control panel. Unfathomably has no equivalent
  guest ACP settings surface.
- PeerTube `1e499b13d1ef16d1be2b2707b3e09f750764c43f`: translation catalog-only
  changes; no runtime federation behavior to port.

## Remaining work

- Patch-review the other 44 latest heads not examined in this focused pass,
  then reconcile their SHAs against the existing review index. The exact number
  of unique, still-unreviewed commits is not yet established because prior
  review records overlap these current heads.
- Keep the 1,412-row historical window, Mastodon weekly and 2025 queues, and
  stale API/UI checklist separate; they overlap and cannot be added into one
  denominator. The historical review-reference index links only 8 commits in
  that window, so no overall reviewed percentage is asserted.

## 2026-10-20 continuation: self-delivery loop comparison
- Cross-project signal: Wanderer issue #1100 reports local follower inboxes being included in outbound Create/Update fanout, causing self-delivery recursion and duplicate feed rows. This is adjacent issue evidence, not counted as a current-head patch review.
- Local behavior: `Pleroma.Web.Federator.Publisher.remote_users/2` resolves to/cc/bcc recipients and retains only cached remote users (`!user.local`). This is the corresponding self-delivery guard; no runtime fix was needed.
- Added a regression test in `test/pleroma/web/federator_test.exs` covering local actors in to/cc/bcc while preserving the remote recipient.
- Validation: `mix format --check-formatted test/pleroma/web/federator_test.exs` passed. The focused ExUnit run did not reach tests: PowerShell lacked `uname`; the Git Bash retry hit `erlang.mk` path splitting for the workspace path containing spaces and spawned recursive make. That process was interrupted; a follow-up query found no remaining matching backend/dependency build process. ExUnit remains unverified, not passed.
- Matrix accounting: still 7/51 patch-reviewed and 44 current-head patches unreviewed. This adjacent issue comparison and test do not decrement that patch-review queue.
