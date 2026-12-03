# Misskey current-head review: streaming resource bounds

## Upstream change

- Queried the official Misskey GitHub commits API on 2026-10-20. Current head
  `8802b29c1336a29c39dfcdd98a1045b9bdef36e6` is a multi-part streaming
  performance and resource-management change.
- The reviewed transport changes set a 1 MiB maximum incoming WebSocket frame,
  disable per-message compression, and terminate clients whose outbound
  buffered bytes exceed 8 MiB. The commit also consolidates reaction packing,
  reuses mute state, deduplicates per-user activity updates, and adjusts
  antenna timeline delivery.

## Unfathomably BE disposition

- The Mastodon streaming endpoint already disables compression, caps each
  connection at 32 topics, closes clients with more than 256 queued messages,
  and drops individual outgoing frames above 8 MiB.
- The 8 MiB application-side mailbox budget now includes the event currently
  being processed as well as unread mailbox messages. This closes the gap where
  one in-flight rendered event could sit alongside a full 8 MiB mailbox while
  remaining within both independent limits. It is an estimated BEAM term-size
  bound; it does not claim direct access to Cowboy's or the kernel's TCP send
  queue.
- The WebSockAdapter default accepted inbound frames up to 10,000,000 bytes.
  The `/api/v1/streaming` endpoint now passes `max_frame_size: 1_048_576`,
  applying the cap before client JSON is decoded. The separate Phoenix socket
  configuration is unchanged.
- Inbound frame size, compression, message count, individual frame size, and
  aggregate mailbox-plus-active-event bytes now have local bounds. The direct
  transport-buffer metric and the remaining Misskey refactors still need
  separate local-path comparisons before this commit can be marked fully
  reviewed.

## Qualification and matrix accounting

- BE changelog and queue-limit regression cases updated. The exact
  `websocket_queue_limit_test.exs` ExUnit module was run directly with Elixir,
  without Mix or application dependencies: all 6 tests passed. This qualifies
  the aggregate queued-plus-active-event budget only; the full streaming
  endpoint and transport frame-size cap remain unqualified. The normal Windows
  Mix path still stops at `majic` because POSIX `arpa/inet.h` is unavailable.
- This is one exact current-head partial disposition, not a completed Misskey
  lane or an increment to an unreconciled matrix-wide count.
