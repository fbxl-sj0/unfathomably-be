# September 22 strict-lint and HA administration follow-up

Scope: the 16 Elixir files in the union of the two September 22 federation and
streaming repair batches. This is not a claim that the entire repository has
been refactored or audited again. Existing Credo checks and thresholds remain
unchanged.

Status rendering, actor preparation, signature-result classification, and native
Nostr compatibility now use smaller helpers without changing authorization,
terminal-versus-transient classification, transaction ordering, or wire formats.

`build_scripts/unfathomably-ha-queue-control.py` uses a hidden Erlang node and
asserts that it is absent from the target visible peer list before operating.
It reads existing cluster credentials privately and only permits check, pause,
or resume of the local background queue. No persistent configuration is changed.

Qualification completed in an isolated source tree and test database:

- 344 regression tests passed; 1 skipped and 2 excluded by existing tags.
- All 16 scoped Elixir files pass strict Credo, retaining all 70 checks.
- Format verification and warning-as-error test compilation passed.
- The new queue helper passed a read-only check and asserted that its
  administrative node is not a visible application peer.

Evidence: `/var/tmp/unf-lint-20260922T2300Z/qualification-2.log` on social-a.
Rollout is guarded B then A, with scoped source and compiled-code rollback.
Deployment completed B then A with warning-as-error production compilation,
scoped source hash verification, readiness checks, and hidden-node queue checks.
Both nodes rejoined the two-member application cluster with database and
replicated local media healthy; service restart counters remained zero.

Read-only production checks found three existing home statuses and held an
authenticated user WebSocket for 65 seconds on each application node and the
public Caddy endpoint. Each connection received two pings and eight live status
updates. No production posts, reactions, follows, or accounts were created.
No boosts arrived during this observation window; their commit-ordering behavior
is covered by the regression suite rather than claimed as a live observation.

The existing FE index fingerprint and service-worker hash matched on both nodes
and Caddy. No FE source or changelog change was needed for this backend-only batch.
PostgreSQL replication was streaming with zero replay lag in the final snapshot.

Application logs were reviewed through 22:42:41 UTC on social-a and 22:42:42 UTC
on social-b, September 22. There were no error-level records. Social-b's one
peer-unavailable warning coincided with the deliberate social-a rolling restart.
Ten startup-only Postgrex client-exit records coincided with the intentional
post-boot ConfigDB application restart, not a database server failure or a
recurring request error. The Config.TransferTask restart-after-boot path was
inspected rather than dismissing these records by their log level. No temporary
administrative-node peer-loss warning occurred with the corrected hidden helper.

Evidence on the application nodes is retained under
`/var/tmp/unf-lint-20260922T2300Z/`; the isolated qualification source tree is
removed after promotion. This app-only verification does not advance the earlier
five-container proxy/archive audit cutoff.

<!-- end of log-audit-20260922-lint-followup.md -->
