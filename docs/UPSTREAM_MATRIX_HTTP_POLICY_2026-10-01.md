# Production HTTP policy: Mbin audit checkpoint

This checkpoint covers a concrete outbound-request policy defect, not completion
of the full 53-source matrix audit.

## Upstream evidence

Mbin commit `565a8db91b6849734ea1d5a656b2e1793a08b848` centralizes its outbound
HTTP clients behind private-network protection and tests redirect destinations:
[official patch](https://github.com/MbinOrg/mbin/commit/565a8db91b6849734ea1d5a656b2e1793a08b848).
The useful lesson is consistent enforcement across production adapters, rather
than copying Symfony-specific client construction into the Elixir backend.

## Local defect and repair

The generic adapter middleware branch in `Pleroma.HTTP` included destination
validation and redirect handling only when the environment was `:test`.
Production Hackney requests therefore skipped the initial public-address check.
Because Hackney's native redirects are deliberately disabled for public-only
requests, legitimate public redirects also remained unfinished.

The repair keeps the existing redirect and address-validation middleware stack
in production. It preserves Gun's connection-pool middleware, Finch handling,
caller middleware, explicit trusted pools and exact private-peer allowlists.
It does not weaken TLS, change DNS policy, alter bridge identities, change
database schemas or raise request timeouts.

## Qualification

- Twelve new production-mode regression cases use the real Hackney adapter
  selection with its network call replaced by a deterministic probe.
- The original source fails nine of those twelve cases; the repaired source
  passes all twelve.
- All 117 tests in the HTTP and rich-media qualification set pass with seed 0
  and warnings treated as errors.
- Strict compilation, formatting and scoped Credo pass. The new test is included
  in the strict lint scope, not treated as inherited lint debt.
- Tests cover initial private destinations, private redirect hops, legitimate
  public redirects, disabled redirect following, guarded pools, operator
  allowlists, trusted pools and preservation of caller middleware.
- The initial adapter-probe assertion failure is retained with the corrected
  red/green evidence. The probe now uses `Tesla.Adapter.opts/2`, matching Hackney's
  actual per-request option merge.

Qualification uses the isolated `pleroma_discovery_test` database. No production
test posts, follows, reactions or direct messages are created.

## Audit boundary

The frozen window remains 2026-09-22 13:59:07 UTC through 2026-10-01 00:00:00 UTC.
Metadata is captured for 52 of 53 sources, totaling 1,412 commits. FediGroups'
authoritative repository mapping remains unresolved. Capturing metadata or
patches is not counted as completing implementation review.

<!-- end of UPSTREAM_MATRIX_HTTP_POLICY_2026-10-01.md -->
