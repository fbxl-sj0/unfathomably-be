# Mute expiration ownership

Account timers delete only account and notification mute rows whose current
database deadline has passed. Renewing a mute or making it permanent supersedes
an old timer without depending on cancellation winning a race. Account mute,
manual unmute and automatic expiry share a transaction-scoped PostgreSQL lock
for that source/target pair. Policy changes and their scheduled job commit
together; cache invalidation follows the existing commit boundary.

Conversation timers carry the exact `thread_mutes` row ID and an immutable UTC
deadline. An early invocation snoozes. Expiry deletes only that row owned by
that user, so unmuting and recreating the same conversation mute produces a
different generation. Expiry does not fetch the original activity or require
it to remain visible, and it does not send a human moderation notification.

## Legacy conversation timers

Old conversation jobs contain only user and activity IDs. The original mute
row has no stored creation timestamp or deadline, so those jobs cannot prove
they own a current mute. They are cancelled with
`unversioned_conversation_mute`, not allowed to clear a replacement. Existing
preferences remain muted. Users can remove them manually, or remove and re-add
a timed mute to obtain a generation-bound timer. Legacy account timers remain
safe because account relationship rows already store their deadlines.

## Consumer-first rolling deployment

Do not activate new conversation producers while an old consumer can claim
their jobs: the old worker ignores additional generation fields.

1. Pause `mute_expire` on both old nodes and wait for their running jobs to
   finish. Bound this wait using the existing worker timeout; do not interrupt
   unrelated queues or migration protection.
2. Deploy the new worker and its `UserRelationship` / `ThreadMute` helpers on
   both nodes, preserving the old producer functions during this phase.
3. Confirm both consumers have the new code before resuming the expiry queue.
4. Deploy the atomic account/conversation producer changes as a second batch.
   A producer rollback must retain the new, safe consumers.

During the short transition, unversioned conversation jobs may be cancelled
conservatively. Do not invent an association between such a job and a newer
mute. No schema migration, protocol activity or production test post is needed.
