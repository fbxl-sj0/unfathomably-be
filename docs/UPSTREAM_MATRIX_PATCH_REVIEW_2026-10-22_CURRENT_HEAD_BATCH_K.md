# Upstream Matrix Patch Review: Current Heads, Batch K

## Fedify security advisories surfaced by Hollo

- Reviewed GHSA-4qhx-hhwf-8685, where an authenticated activity ID from a
  different origin could claim another server's identifier and take its
  idempotency slot. Unfathomably's inbox guard calls
  `Pleroma.Object.Containment.contain_origin/2` before receiver handling; that
  comparison normalizes the full origin tuple (scheme, IDNA-normalized host,
  and effective port). Its existing regression covered a different host.
- Reviewed GHSA-8863-8468-7hq7, where a redirected actor document could
  attribute its keys to a different requested actor. The shared-key resolver
  requires the fetched document's `id` to equal the exact requested actor ID,
  checks redirect origin, and verifies that exact actor's key delegation.
  No corresponding source defect was found.
- Corrected the inbox error detail from “share a host” to “share an origin” and
  added regression coverage for a same-host HTTP/HTTPS mismatch and a
  same-host non-default port mismatch. This aligns the diagnostics and tests
  with the already-enforced policy; it does not broaden or narrow acceptance.

## Qualification

- Regression cases added; not run in this audit slice.
- No FE, dependency, runtime, database, or deployment change made.
- The 52-project matrix audit remains in progress; this note records advisory
  comparisons, not completion of the matrix audit.
