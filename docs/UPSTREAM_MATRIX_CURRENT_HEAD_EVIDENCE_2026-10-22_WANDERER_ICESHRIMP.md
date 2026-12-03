# Current-head evidence: Wanderer and Iceshrimp.NET (2026-10-22)

## Wanderer

- Repository: https://github.com/open-wanderer/wanderer
- Exact current-head SHA: `298d3369354862d96bd1f769880a047ca90e2b2e`
- Upstream patch removes the PocketBase `created<=@month` notification filter, which excluded ISO-timestamped notifications for much of the year. It retains recipient and optional seen filters, with regression tests for both query shapes.
- Local comparison: the targeted Unfathomably FE search for notification month cutoffs returned no matches. The PocketBase-specific defect has no matching local filter.
- Disposition: no source change. Exact patch: https://github.com/open-wanderer/wanderer/commit/298d3369354862d96bd1f769880a047ca90e2b2e

## Iceshrimp.NET

- Repository: https://iceshrimp.dev/iceshrimp/Iceshrimp.NET
- Matrix SHA: `6ec06d40161368f358826e81621e5398a87aa09f`
- Public repository metadata identifies the commit as `[docker] Also patch ca-certificates for non-CI builds` (2026-10-21). The current Dockerfile installs `ca-certificates` in its runtime image.
- Local comparison: canonical BE `Dockerfile` installs `ca-certificates` in both build and runtime stages and enforces minimum Ubuntu package version `20260816ubuntu0.22.04.1` in both stages.
- Limitation: the exact commit page, `.patch` route, and Forgejo API returned the sign-in HTML rather than the commit diff. The current tree and local counterpart indicate the CA-bundle behavior is already present, but this is partial evidence, not a complete patch-level disposition. Do not count this SHA as closed until the exact diff is accessible.

## Scope and result

No source, changelog, test, build, or deployment change was made. No aggregate matrix count was changed; the unique SHA-to-receipt crosswalk remains unresolved. The reported brief Proxmox 1/2 outage was recorded as context only; no server logs or application availability were inspected in this review.