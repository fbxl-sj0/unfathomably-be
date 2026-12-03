# WAFRN current-head poll interoperability review

- Repository: `wafrn/wafrn` on Codeberg, branch `main`.
- Reviewed head: `eb538e20402244b9335f6548369cb658d8beb9da` (2026-10-21).
- Scope: ActivityPub poll serialization, inbound poll-vote handling, update scheduling, and focused vote tests in merge request #867.
- This is a patch-level disposition for the poll-related paths, not a review of all 248 files in the merge.

## Observed wire behavior

- WAFRN represents a poll as an ActivityStreams `Question`, with `oneOf` or
  `anyOf` options, option names, reply totals, `endTime`, optional `closed`,
  and `votersCount`.
- A vote arrives as a `Create` carrying a `Note` whose content is empty, whose
  `name` exactly matches an option, and whose `inReplyTo` identifies the local
  WAFRN post URL for the poll. This is distinct from assuming every peer sends
  the same poll-answer object shape.
- The receiver checks the parent poll and option, sender/object trust, poll
  closure, author block lists, duplicate remote vote IDs, and the one-option
  rule for single-choice polls. Invalid or irrelevant replies are left alone;
  closed or blocked votes are acknowledged without changing counts.
- Accepted votes invalidate the cached poll object and schedule a delayed
  poll update. The closure job is keyed to the expected end time and skips if
  the poll was changed; only locally authored polls are sent.
- The new tests cover repeated deliveries, single- versus multiple-choice
  behavior, closed polls, actor mismatch, user/server blocks, normal replies,
  unknown options, and replies to non-polls.

## Disposition

- **No new wire-format adapter required:** `Transmogrifier` converts an
  incoming `Note` with `name` and `inReplyTo` to `Answer` only when the parent
  resolves to a `Question`. The Answer validator enforces actor attribution,
  host matching, and parent visibility. The existing `mastodon-vote.json`
  fixture has the same empty-content Note shape, and its test verifies that the
  answer increments the matching option.
- The review exposed a separate accounting defect: `Object.increase_vote_count`
  updated `votersCount` even when the Answer name matched no poll option. The
  option-matching guard and regression test are now added to canonical BE, with
  an Unreleased changelog entry.
- A separate review remains for repeated or multiple distinct Answers from one
  actor. The WAFRN implementation has explicit per-actor choice constraints;
  this patch does not claim those semantics are equivalent locally.
- Tests and deployment remain unverified. The Windows `:magic` dependency
  needs `arpa/inet.h`; Midcom timed out, WSL has no installed distribution, and
  Docker is unavailable. Production social containers were not used as test
  runners.
- Next: qualify this focused test on a non-production Linux runner, then review
  per-actor poll vote semantics and continue the remaining matrix heads.

## Qualification environment note

- The available Windows toolchain cannot compile the `:magic` dependency
  because `arpa/inet.h` is unavailable.
- Midcom SSH timed out; this workstation has no WSL distribution or Docker
  runtime. The Proxmox resource filter surfaced the running social containers,
  which are production and were not used as test runners.
- The separate uploaded-media symlink guard is present in canonical BE but
  remains unqualified. The existing eMudhra TLS hardening entry was preserved.
