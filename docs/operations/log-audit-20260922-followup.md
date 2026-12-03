# Social-stack log audit: September 22 follow-up

## Scope and evidence

The previous completed cutoff was 2026-09-22 13:59:07 UTC. This audit collected
system journals through approximately 20:46 UTC from social-a (CT101), social-b
(CT130), caddy-a (CT116), caddy-b (CT117), and media-archive (CT131). It also
examined PostgreSQL's file log, job queues, replication, relation statistics,
readiness, service state, and all three media synchronization members.

Root-readable journal snapshots are retained on each guest at
`/var/tmp/unf-audit-20260922-followup/journal.jsonl.gz`. Raw request bodies,
credentials, and user tokens are not included in this report.

## Source repairs

1. Two social-b WebSocket connections crashed at 16:30:04 UTC in the Announce
   renderer when its object was nil. Boost rendering now requires a surviving
   object and parent status; batch lookup also handles absent objects.
   Tombstones and missing statuses do not become JSON-null stream payloads,
   and both authenticated and anonymous delivery paths preserve the socket.
2. Forwarded Mastodon Update identifiers such as an object URL followed by
   `#updates/...` returned a Note when fetched. The verifier now reconstructs
   an Update only when the identifier is anchored to that exact fetched object.
   Content and addressing come exclusively from the origin response. Existing
   author, HTTPS origin, public visibility, and forwarding-marker checks remain.
3. A real Hubzilla Create returned a valid-shaped RsaSignature2017 marker whose
   creator was the actor URL itself. The old fragment-only check rejected that
   shape before origin authentication. Bare actor URLs are now accepted as
   markers, not as cryptographic authorization; canonical fetching is mandatory.
4. Signature retry jobs collapsed all forwarding verification failures into
   actor-signature mismatch. They now retain envelope, marker, audience, and
   origin rejection reasons in terminal outcomes and structured diagnostics.
5. Tags are metadata, not delivery addressing. A tag containing the Public URI
   can no longer make a private forwarded activity pass public-audience checks.

## Other signals investigated

- Both application nodes were ready, with two connected BEAM nodes and no
  unexpected systemd restart count. Earlier readiness 503 windows corresponded
  to deployment drains; cluster disconnects corresponded to service restarts.
- PostgreSQL replication was streaming with zero byte lag. No blocked or
  long-running transactions were present, and the database deadlock counter was
  zero. The database occupied about 68 GB. Table estimates and cumulative
  counters differ substantially after maintenance, so low `n_live_tup` alone
  was not treated as proof that a large relation was empty or safe to rewrite.
- Remote-activity cleanup continued removing bounded orphan batches. Oban
  cleanup reported successful reconciliation with zero failures. Scheduled
  reply refresh work was future-dated, not a stalled retry backlog. The guarded
  database-repack timer remains enabled; no destructive database cleanup or
  primary promotion was performed.
- All three media members were idle and converged: 3,215 files, zero needed
  files/bytes, zero pull errors. Both BE nodes serve local media; only the
  archive member mounts the NAS. Caddy-a alone held the VIP.
- A logged PeerTube 502 involved a 173,350,546-byte file. The same signed proxy
  URL returned HEAD 200 and byte-range 206, including an open-ended request
  bounded to 67,108,864 bytes. The unbounded-download safety cap is retained.
- The Twitter-style media URL returned 401 at its origin. A browser.pub URL
  returned HTML rather than media. These responses were investigated directly,
  not treated as evidence of a broken local upload store.
- Mastodon actor lookups and several RSS/origin requests timed out or returned
  upstream 5xx/429 responses. Existing bounded retries/cooldowns remain; no
  authentication, rate-limit, or SSRF checks were disabled to hide failures.
- Unsupported forwarded Like/Announce mutations remain subject to verification;
  accepting a transport signature alone would not establish their author's
  authority. Their precise rejection reasons are now available for later audits.

## Qualification

An isolated staging tree used the existing `pleroma_discovery_test` database,
not production data. The focused regression, forwarded verification, signature
retry, existing StatusView, and existing streamer suites passed: **144 passed,
1 excluded**. New tests cover stream continuity, missing targets, Tombstones,
valid boosts, canonical edit reconstruction, wrong authors/IDs, private edits,
bare creator markers, and public-tag confusion.

Formatting passed. Strict Credo is not clean: the corrected ten-file scope
reported 28 refactoring opportunities and five design suggestions, including
nesting in the streaming guards. A first invocation incorrectly expanded to
the full repository and exposed a much larger existing style backlog. No
checks were disabled, and no claim of a clean project-wide lint gate is made.

## Deployment and final checks

The qualified source batch was rolled to social-b, then social-a. Both
production builds passed `mix compile --warnings-as-errors`. Source hashes
matched the canonical backend deployment manifest on each node. No migration,
database role change, production social write, or frontend rebuild was needed.

The prior source and application beams are retained in a roughly 12 MB backup
on each node:
`/var/backups/unfathomably/source-before-log-audit-20260922T2100Z.tgz`.

Both nodes regained readiness and two connected BEAM nodes. PostgreSQL was
still streaming with zero byte lag. Authenticated home timelines returned 200
through social-a, social-b, and public Caddy. WebSockets on all three paths
stayed open for 60 seconds, each receiving the same five real update events
and two pings, with no null payloads or unexpected closes. No synthetic posts
were created. The served FE entrypoint and service worker match the current
canonical FE build on both nodes and the public site.

The post-rollout log review found no API 5xx responses or renewed WebSocket
render crashes. The two direct-node timeline probes deliberately bypassed
Caddy and caused forwarded-IP warnings; the public Caddy request did not.
Deployment health-check refusals and peer disconnects stayed within restart
windows. The archive member remained free of warning/error signals.

The common completed audit cutoff across all five containers is
**2026-09-22 21:22:30 UTC**. Proxy/archive deltas extend through 21:23:45 UTC.

## Follow-up signals, not claimed resolved

- The 16:30 crash correlated with a Nostr group Announce whose Note was present
  by the database inspection. The render guard fixes the crash, but does not
  prove whether the original absence was transaction visibility, cache state,
  or a repair race. Publication ordering deserves a separate focused trace.
- Two incoming jobs were making bounded retries for `native_nostr_not_found`
  at attempt two after deployment. They were not cancelled merely to clear
  the queue. A publisher job remained scheduled after a remote response timeout.
- Strict lint's style/design findings remain as reported above; they were not
  hidden or described as a passing lint gate.

<!-- end of log-audit-20260922-followup.md -->
