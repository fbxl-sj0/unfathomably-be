# microblog.pub SourceHut current-ref review

Review date: 2026-10-24

## Ref and patch

The authoritative project is `~tsileo/microblog.pub` on SourceHut; its GitHub
repository identifies itself as a mirror. The matrix v2 ref's official
SourceHut log feed reports head
[`9c8693ea555d6363c8e56798df640489fa6b4f44`](https://git.sr.ht/~tsileo/microblog.pub/commit/9c8693ea555d6363c8e56798df640489fa6b4f44),
dated 2023-07-14 15:50:26 UTC, subject `Quick hotfix for retries`.

The patch changes both incoming and outgoing retry-limit checks from equality
with the maximum to greater-than-or-equal. This makes the terminal state
robust if a stored or manually-adjusted attempt count exceeds the configured
limit.

## Local comparison

The analogous Unfathomably exhaustion predicates already use inclusive limits:

- `ReceiverWorker` uses `attempt >= @transport_retry_limit`,
  `attempt >= @remote_object_retry_limit`, and
  `attempt >= @native_nostr_retry_limit`.
- `RemoteFetcherWorker` compares `job.attempt >= job.max_attempts` for
  retry-limited transport failures.
- The Oban janitor uses `>=` for exhausted transport, Nostr, and persistent
  publisher/receiver server-error attempts.

The focused source search found no equality comparison against a retry maximum
in the worker and ActivityPub paths inspected. No source change is needed for
this patch.

## Result and scope

This closes the SourceHut transport-access gap and reviews the latest commit on
the matrix's v2 ref. It does not alter the protected head CSV, prove the full
repo/SHA lane join, or complete the remaining current-head matrix review.
No test, build, deployment, or changelog change was made.
