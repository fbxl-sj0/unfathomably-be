# Reply, stream and hashtag qualification boundaries

Reply adapters may supply a cached Activity struct, but only its stored ID is
authoritative. The normal CommonAPI posting pipeline must resolve that ID,
check visibility and reply policy, and validate every inherited group before
persisting a reply. An alternate client-supplied group does not replace the
stored parent's moderation scope.

A WebSocket subscription is not a perpetual read grant. Final status rendering
reloads the stored Activity and Object before checking access. The socket tests
queue an old snapshot after an unfollow, audience withdrawal or deletion. An
authorized event queued by the same sender provides an ordered completion
barrier, rather than inferring successful suppression from a timeout alone.
Both initial updates and edits use this boundary.

Hashtag follows lock the user's row before counting subscriptions. The private
two-node qualification fixture uses independent BEAM instances and SQL pools,
parks a real first follow before commit, and observes the contender waiting on
that exact user's PostgreSQL tuple and transaction lock. It covers competing
different tags, first-writer rollback and same-tag idempotence at the last slot.
Fixtures remove only their own tags and subscriptions.

These tests do not authorize production test posts or follows. They do not
prove arbitrary foreign software interoperability, full HA failover, or the
entire browser page soak. Qualification receipts must record actual outcomes.

<!-- end of REPLY_STREAM_AND_HASHTAG_BOUNDARIES.md -->
