# Upstream matrix patch review, 2026-10-20, batch 80

## Implemented

- Bonfire's current configuration documentation calls out email-link replays
  after scanner visits and double-clicks. Unfathomably's account-confirmation
  handler previously cleared the token after the first visit and rejected the
  second visit. Repeat visits now return the same harmless success redirect
  once a local account is confirmed; an unconfirmed account still requires its
  exact token. A controller regression test covers the repeated visit.

## Other current-head dispositions

- NodeBB `b609bd3f8865ef7340b8c8be855d2e9090228b9d` temporarily regressed
  single-object Emoji tags; its follow-up `740511cf0d30547e8aa4969721442e127ff91ab7`
  restored single-object support. Unfathomably already handles this shape and
  its note-handling tests cover valid and malformed single-object tags.
- Pixelfed `de68ab45ea059bcf1de85a7ad61bea93146d7531` makes legacy
  polymorphic user-filter cleanup delete duplicate IDs in chunks. The target
  schema is Pixelfed-specific, and this patch does not provide a bounded
  duplicate-candidate scan to transfer directly.
- AT Protocol `9f66a7e54b030700c03eda0bdbf35ffe756f4cd8` adds a read-side
  compatibility override for third-party Grain photo records that omit a
  required alt field, while keeping PDS write validation strict. This is
  specific to the Bluesky AppView's Lexicon resolver; no equivalent custom
  record read path was found in Unfathomably's bridge.
- AT Protocol `8f324e2293f438bd436c4324efb43237dfcbc4fe` derives starter-pack
  attribution from notification `reasonSubject`. No corresponding starter-pack
  notification hydration path was found under `lib/pleroma/atproto`; importing
  the behavior without that feature would not change current federation.
- Diaspora's current GitHub head is July 2026; its latest listed commits are
  maintenance and development-environment changes, with no newer October
  behavior patch in the queried history.

No tests, lint, build, or deployment were run for this batch.
