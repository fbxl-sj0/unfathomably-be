# Matrix Source Review: GoToSocial and snac2

Review date: 2026-10-20

## GoToSocial

Official source: <https://codeberg.org/superseriousbusiness/gotosocial>

- Current `main` head observed: `d02dc1533a89aa71aed9235ececfc6676795693f`,
  dated 2026-10-19.
- Commit `d02dc1533a89aa71aed9235ececfc6676795693f` catches a `JSON.parse`
  failure when formatting the response body in the admin ActivityPub URL
  debugger, leaving HTML or other non-JSON bodies intact.
- Unfathomably FE has no matching ActivityPub URL debugger. Its shared API
  error formatter already catches JSON parse/read failures, caps response
  buffering at 64 KiB, bounds reads by a timeout, and falls back safely. No
  parser change is needed from this commit.

## snac2

Official source: <https://codeberg.org/grunfink/snac2>

- Recent history returned commit `0c4f33b24c41fe38a5fb8ace5f72faac36577590`
  on 2026-10-17. Three behavioral diffs in the returned history were inspected.
- `8ff34e4fd24d5fcea4e652ee4d153df33bd73e1e` recognizes an `RE: <URL>` quote
  of the current user's own post and adds `quoteUri`/`quoteUrl`. This is a
  snac composition heuristic, not an ActivityPub server behavior to copy.
- `f4d4718b3533ef28b7570d1299f3eb4dd55a9df3` converts poll choice values with
  snac's typed `xs_number_get_l` before indexing. Unfathomably's Mastodon API
  schema already casts `choices` as an integer array, and its vote path
  normalizes and validates choices before using them. No conversion change is
  justified.
- `eada63b66f00a376424c2ff55918e028d5c870ec` removes stale incomplete token
  files. That repair addresses snac's file-backed token lifecycle. Unfathomably
  stores OAuth credentials in SQL and creates them with an insert/authorization
  exchange path; a nil user is also valid for app-only credentials. Purging
  rows by missing user would therefore be unsafe. The existing local-state
  janitor removes expired tokens and used/expired authorizations in bounded
  batches.

## Disposition

No runtime code change was selected from these diffs: their failure modes are
either already covered by stricter local behavior or depend on a different
storage/composition model. The separate Bonfire join-boundary regression is
recorded in the continuation ledger and has not yet been run. These receipts do
not close the remaining matrix source-head or commit-review queues.
