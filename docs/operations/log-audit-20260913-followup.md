# Log audit: September 13, 2026 follow-up

## Scope and evidence

- Application review resumed at 2026-09-13 03:52:12 UTC, the previous recorded
  boundary, and continued through 12:13:16 UTC.
- System warnings were also collected from 03:22:44 UTC to close the previous
  system-log coverage gap. There were no system warnings in this interval.
- The initial application capture contains 33,631 lines, 39 warning-level
  messages, four media-proxy HTTP 502 responses and six media-proxy HTTP 504
  responses. No application error-level entries or HTTP 500 responses appeared.
- Follow-up captures contain 1,489 and 174 lines. The post-restart subset plus
  final tail contains 387 lines without application warning/error-level entries
  or HTTP 5xx responses. These are overlapping captures, not unique event totals.
- PostgreSQL's actual log file was reviewed in addition to journald. Queue
  errors and cancellations were inspected separately because short Oban
  retention means a current job snapshot cannot count an entire audit interval.
- Evidence is retained on .41 at
  `/var/tmp/unfathomably-log-audit-20260913-followup`.

The authoritative repositories remain `../unfathomably-be` and
`../unfathomably-fe`. The working rebased-fbxl directory is not a deployment
source. No new local-user posts, follows, reactions, messages or accounts were
created for this audit.

## Source repairs

### Featured Create envelopes

Two known snac profiles, `https://hj.9fs.net/p` and
`https://snac.lab8.cz/pmjv`, advertised featured collections containing embedded
Create activities. Our pin extractor selected the activity ID, such as a URL
ending in `/Create`, rather than the enclosed post ID.

A direct ActivityPub GET confirmed HTTP 404 for the envelope URL and HTTP 200
for its actual post. This was a local compatibility defect, not an absent post.

The shared featured-item parser now extracts one object reference from a Create
envelope, including URI-only objects. Malformed Create objects do not fall back
to the envelope ID. Distinct pin IDs are deduplicated before the existing
150-item limit. Embedded post content is not trusted or imported directly:
the normal object fetcher still authenticates and validates the target origin.

After deployment, two normal ActorCollectionRefreshWorker jobs were queued for
these existing actors. Jobs 96564055 and 96564056 completed on their first
attempt. All five pins now reference actual object URIs, and all five objects
are present locally as Notes. This was repair of existing remote cache data,
not synthetic content creation.

### Non-blocking retained-object bookkeeping

The remote and group cleanup workers updated retained candidates in a plain
multi-row UPDATE. The log contained 21 slow timestamp-only updates, including
250-row batches taking 15.68 and 15.74 seconds. A batch could retain locks on
earlier rows while waiting for another active writer.

Both workers now share RetainedObjectMarker. Its candidate subquery selects
rows in ID order with `FOR NO KEY UPDATE SKIP LOCKED`, and the outer UPDATE
changes their timestamps in the same statement. Busy rows remain eligible for
a later pass. NO KEY UPDATE also permits foreign-key readers.

This changes bookkeeping contention, not pruning eligibility: local interaction,
bookmark, group, age and other retention safeguards are unchanged. It does not
delete additional objects or modify post content. A real cross-connection test
holds one object lock, proves that another retained object is updated without
waiting, then releases the lock and proves that the skipped object can be
revisited. Four RemotePostCleanupWorker jobs completed after deployment.

The slow-query log did not have lock-wait logging enabled. Therefore the
15-second historical durations are not proof that every such wait was caused
by row locking; the reproduced blocking behavior is what the source repair
addresses.

## Other investigated signals and limits

- A separate Misskey poll update took 27.19 seconds. Five transactions waiting
  on the same object's advisory lock then completed. Its original blocking
  transaction cannot be established from the old logs. This is not claimed
  fixed by the retained-row change.
- PostgreSQL `log_lock_waits` was enabled with ALTER SYSTEM and configuration
  reload, without a database restart. The previous value, off, is recorded
  with the rollback evidence. This preserves future blocker details rather
  than suppressing slow-query messages. Rollback is
  `ALTER SYSTEM SET log_lock_waits = 'off'; SELECT pg_reload_conf();`.
- The four janitor quote-recovery runs covered 57 different records. The
  existing persistent daily verification timestamp and per-host bounds are
  functioning; these were not the same records being requeued every hour.
  Pending authorization is not promoted to accepted merely because a fetch
  fails.
- One PeerTube Update targeted an existing Video Tombstone. One reply failed
  checks against a followers-only parent's audience. Existing deletion and
  visibility protections were retained; the logs do not establish a safe
  basis for bypassing them.
- The interval included 36 accepted origin-authenticated forwarded activities,
  alongside 15 rejected actor/signature mismatches. Those failures are not
  evidence that all forwarding is broken, nor proof that every rejected
  forwarded activity is malicious. No signature or origin guard was relaxed.
- Remote featured-collection HTTP 500s, actor timeouts, media rate limits and
  interrupted media bodies remain explicit peer/transport observations.
  A media HEAD request returning 405 was followed by a GET returning 200;
  the warning alone is not proof that the original image is missing.
- Nostr reconnect logs included 677 DNS failures and 283 HTTP 530 responses
  for groups.0xchat.com, plus remote closes and HTTP 521 responses for
  relay.damus.io. The existing bounded reconnect policy was retained. These
  remote outcomes are not claimed repaired locally.
- One Bluesky provisioning attempt received `email_not_supported` and entered
  the existing 24-hour deferral. The PDS admission policy was not bypassed.
- The restart produced six info-level Postgrex client-exit entries and four
  PostgreSQL user-requested statement cancellations during the existing
  startup connection turnover. Subsequent application requests succeeded.
  A startup `WITH local_creates` query took 14.75 seconds; this is retained as
  a performance observation, not called a newly repaired query.

## Database and host state

At the initial snapshot the database occupied 119 GB; the filesystem had
210 GB available at 44 percent utilization. Memory had approximately 4.8 GB
available. No blocked sessions, idle transactions, active queries older than
one minute or duplicate incomplete remote-fetch targets were found in the
scoped checks. PostgreSQL recorded zero deadlocks.

PostgreSQL statistics had reset during the previous unclean restart.
In particular, the small objects-table `n_live_tup` value is not evidence that
most objects vanished. Activities and users subsequently autoanalyzed and
autovacuumed. No database rewrite, bulk deletion, upload removal or storage
migration was performed.

The last snapshot again had zero blocked sessions, idle transactions and
long active queries. The service remained active with PID 21247 and
NRestarts=0.

## Qualification and deployment

- 46 focused backend tests passed against the isolated
  `pleroma_discovery_test` database as `pleroma_test`.
- Coverage includes nine new regressions plus the existing actor-collection,
  remote-post-cleanup and group-discussion-cleanup suites.
- Strict scoped Credo: 57 baseline findings, 57 current findings, zero
  introduced findings. This is not a claim of whole-repository lint cleanliness.
- Production compilation with warnings treated as errors succeeded. The
  service was stopped before compilation because dependency builds can replace
  modules used by the running VM.
- Backend 3.7.0 restarted at 2026-09-13 12:09:48 UTC. Brief reverse-proxy 502s
  during startup ended when the instance endpoint became ready.
- Root, instance API, Books and Notifications HTTP checks returned 200 in
  approximately 65-83 ms. These are HTTP checks, not an authenticated browser
  audit or ten-minute soak.
- Scoped source checksums and upload-directory snapshots passed. The other
  960 backend modules matched their canonical source; the four changed/new
  modules were qualified and installed separately.
- All 1,930 frontend build-owned files matched the canonical frontend artifact.
  No frontend source file was newer than that qualified build. FE code,
  version and changelog were left unchanged because this audit found no
  frontend source repair. An unnecessary rebuild was avoided.

Rollback source and compilation evidence:
`/var/backups/unfathomably/20260913T120844Z-featured-retention-repairs`.

The final source manifest is `final-installed-source.sha256` in that directory.
The last complete log-review boundary is **2026-09-13 12:13:16 UTC**, not the
later documentation synchronization time.

<!-- end of log-audit-20260913-followup.md -->

