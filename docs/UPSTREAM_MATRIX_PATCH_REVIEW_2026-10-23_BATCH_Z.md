# Upstream Matrix Patch Review, 2026-10-23, Batch Z

## WordPress ActivityPub remote-follow rate-limit revalidation

- Upstream commit: `Automattic/wordpress-activitypub@f526c581ee3bbc312dd2188f23cfe43eebcf564c`, "one rate limit for every endpoint that has one (#3830)".
- Primary patch: <https://github.com/Automattic/wordpress-activitypub/commit/f526c581ee3bbc312dd2188f23cfe43eebcf564c.diff>.
- The prior matrix evidence described the local implementation as per-node Cachex. That description was stale.
- Canonical BE already applies `Pleroma.Web.Plugs.RemoteFollowRateLimiter` to the remote-follow GET action. The limiter derives a trusted-client-IP HMAC bucket and uses `Pleroma.Web.Plugs.RateLimiter.SharedCounter` for atomic PostgreSQL-backed increments. It fails closed when trusted IP metadata, the secret, or the shared counter is unavailable; returns rate-limit headers and `Retry-After`; and removes expired counters in bounded batches.
- This provides the remote-follow throttle from the upstream commit without the old node-local counter limitation. No duplicate source patch is justified.
- Updated the exact CSV row from `native_remote_follow_rate_limit_gap_accepted_implementation_pending` to `native_remote_follow_rate_limit_shared_db_implementation_present_qualification_blocked`, and replaced the stale Cachex evidence. This row remains open and is not counted as qualified or closed.

## Qualification result

- Focused test: `test/pleroma/web/plugs/remote_follow_rate_limiter_test.exs`.
- The test did not reach ExUnit. A native Windows invocation failed while the `gun` dependency's Erlang Makefile tried to launch `uname`. Running through Git Bash from the workspace path with spaces caused `erlang.mk` to parse the path as separate Make targets; that run was interrupted promptly. A temporary no-space drive mapping removed that path problem, after which Mix stopped at an `eblurhash` lock mismatch. The installed Mix also does not support the attempted global `--no-deps-check` option.
- No dependency fetch, lockfile edit, source edit, deployment, or product changelog edit was made. The temporary drive mapping was removed. Treat the test as blocked before execution, not as a test failure or pass.

## Next action

Reconcile the local `eblurhash` checkout with the existing lock in a controlled runner, or use a qualified Linux runner, then run the focused test. Continue reviewing current matrix heads after Batch Y; this revalidation does not complete the broader matrix audit.
