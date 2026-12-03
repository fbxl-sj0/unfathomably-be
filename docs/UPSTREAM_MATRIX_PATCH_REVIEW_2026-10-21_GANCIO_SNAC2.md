# Current-head review: Gancio and snac2

Reviewed 2026-10-21 against the projects' current public heads and primary
changelogs/diffs.

## Gancio

- Gancio 2.0.0-beta.6 adds FEP-8a8e `displayEndTime` support (`ce46f83`). The
  FEP default is to show an end time when present; an explicit `false` means
  not to display it. The FE event schema now accepts snake-case, compact
  JSON-LD, and expanded JSON-LD spellings and suppresses the displayed end
  time only for an explicit false value.
- Gancio 2.0.0-beta.7 fixes its custom task manager retrying successful
  one-shot tasks (`59750ff`). This is scheduler-specific behavior rather than
  an ActivityPub wire change, so it was not transplanted into the Oban worker
  system.
- Gancio's no-venue online-event presentation (`1ed0a0c`) has a local analogue
  in the existing Events discovery UI, which exposes online event links. The
  standard status-event online-only rendering path still merits an end-to-end
  federation check; this review does not claim that path is closed.

## snac2

- The current head removes its experimental PeerTube `video/mp4` attachment
  fallback (`a15da19`, `7d3f150`, reverted by `b987757`). The reverted behavior
  was not imported.
- The surviving `RE:` quote parser change (`7c36898`) accepts a missing space
  after the prefix. No corresponding change was made because that plain-text
  client convention has not been established as a safe or useful quote signal
  for Unfathomably's structured quote workflow.

This is a bounded current-head disposition, not closure of either platform's
historical commit audit or of the wider matrix.

## Additional current-head checks

### GoToSocial

- PR #5069 checks that fetched account identifiers, account URLs, and the
  original request URI share a host; status `id`, `url`, `attributedTo`, and
  final dereference URI are checked similarly. Malformed host parsing is
  classified as malformed input. This is a security-relevant candidate, but
  no duplicate guard was added in this batch: the existing Unfathomably
  containment path needs an explicit compatibility comparison for canonical
  profile URLs before changing acceptance behavior.
- Primary source: https://codeberg.org/superseriousbusiness/gotosocial/pulls/5069

### Mastodon

- Current PR #41232 moves the mark-all-read action out of the notification
  column menu. The local notification surface already provides a direct button
  and disables it when the account cannot mark notifications read, so no
  change was needed.
- Primary source: https://github.com/mastodon/mastodon/pull/41232

### BookWyrm

- Current main head is `45c86b12d347`. PR #4137 removes per-user ownership
  from Series actors so series identity is instance-wide. This is a useful
  interoperability model, but this backend has no corresponding first-class
  series object/actor to migrate in this bounded patch; no pretend partial
  Series federation was added.
- PRs #4223/#4225 add list filtering and search. The FE already has book
  library status/search filters and catalogue search, so no duplicate control
  was added.
- PR #4240 changes BookWyrm's “most loved” aggregation to count distinct
  raters. Unfathomably has no equivalent ranking surface, so this does not
  justify introducing a new ranking API.
- PR #4244 redirects after deleting a BookWyrm status; the local status detail
  route's remote-delete behavior remains a separate follow-up, not assumed
  solved by the user-initiated delete flow.
- PR #4245 updates aiohttp, which does not apply to this Elixir/TypeScript
  runtime.
- Primary sources: https://github.com/bookwyrm-social/bookwyrm/pull/4137,
  https://github.com/bookwyrm-social/bookwyrm/pull/4223,
  https://github.com/bookwyrm-social/bookwyrm/pull/4225,
  https://github.com/bookwyrm-social/bookwyrm/pull/4240,
  https://github.com/bookwyrm-social/bookwyrm/pull/4244,
  https://github.com/bookwyrm-social/bookwyrm/pull/4245
