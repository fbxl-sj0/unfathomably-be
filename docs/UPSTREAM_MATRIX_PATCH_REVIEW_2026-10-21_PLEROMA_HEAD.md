# Pleroma develop head review

The authoritative source is the Pleroma Forgejo repository, not its former
GitLab API path. The current `develop` head observed for this review is
`687fa6e1b222ec3ebd1d7eb400b579ea86333312` (2026-10-04), a documentation
merge clarifying Erlang installation with mise. The latest 50-commit window is
mostly documentation, dependency metadata, and CI maintenance.

## Runtime changes checked against Unfathomably

- `6a5ca6213a7965094769b7e51658c958984972ce` enables the OSS Oban Reindexer
  weekly to limit `oban_jobs` index bloat. The canonical BE already configures
  `{Oban.Plugins.Reindexer, schedule: "@weekly"}`; no change is needed.
- `635bc19ac8bcb470579d71c23310eb476f3460dc` wraps a followed-actor subquery
  in `ARRAY(SELECT ...)` so PostgreSQL plans it as an InitPlan instead of
  repeatedly charging/scanning it during notification filtering. The canonical
  BE already uses this shape and additionally normalizes blocked hostnames and
  handles nickname domains; no change is needed.
- `820e80bdc791630a29fa53fc79a78fb11fb5ede3` corrects a private helper typo in
  `IdempotencyPlug`. The canonical BE already uses `cache_response/4`, with an
  additional lock parameter in its idempotency flow; no change is needed.
- Pleroma reverted the extensionless MediaProxy content-type detection in
  `f672ab337c53fcb7ef50baaf5d03c40c24e2aed9`. Do not backport the reverted
  heuristic; the revert is evidence that the intermediate behavior was not
  retained upstream.

These are existing-behavior confirmations, not new backports. The Pleroma head
review did not produce a source or FE change in this batch.
