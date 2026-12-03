# Upstream matrix patch review: Batch BR

## WAFRN

- Reviewed merged PR #867, `2026.10.02 - POLLS, Bluemoji, preparation for fulltextsearch, fixes the number 4` (merge commit `eb538e20402244b9335f6548369cb658d8beb9da`; head `bed77b1ab4e7fc9134735c50f892bbce584e5b83`). The 90-file diff is mostly AT Protocol poll/chat features, dependencies, and build/documentation work. The ActivityPub poll vote handler is the transferable portion reviewed here.
- WAFRN accepts its poll-vote `Note` only when it has a string `name`, no body content, and a reply target resolving to a local poll. It also checks that the poll is open, the named option exists, the inline object is trusted, the poll owner has not blocked the voter, and the vote is not a duplicate before persisting it and scheduling poll updates.
- Unfathomably already normalizes contentless `Note` poll votes to `Answer` and already supports PieFed's `PollVote` envelope. It previously normalized any `Note` with a `name` replying to a `Question`, including body-bearing comments. The backend now leaves body-bearing replies as `Note`; a focused regression test was added. Qualification remains outstanding.
- Review remains open for WAFRN's other ActivityPub thread/JSON-LD changes; this batch does not close the WAFRN matrix lane.

## Iceshrimp JS

- The 64-megapixel/16,383-axis candidate is already exceeded in strictness by Unfathomably's image metadata driver, which limits optional blurhash processing to about 20.97 megapixels and 16,384 pixels per axis. No duplicate cap was added.
- The broader Iceshrimp JS security-patch comparison remains open.

## microblog.pub

- No new authoritative upstream commit range was established in this batch; the Sourcehut project log remains the source of truth and its current head is still unverified.

## Progress

- Current matrix: 51/54 platform lanes complete; Iceshrimp JS, WAFRN, and microblog.pub remain open. WAFRN has one reviewed and repaired interoperability defect, but its lane is not closed.
- Historical commit ledger: unchanged; it remains a separate task.
- No tests, lint, build, or deployment were run in this batch.
