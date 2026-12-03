# Fedify 2.4.5 Matrix-Head Review

Reviewed upstream head: `4648c04e91cb2911fb5dc740c887476d11db6f9c`.

Scope: functionality review of the 54-commit patch series represented by this
saved matrix head. This receipt closes the previously open remainder of the
release review. It does not create a second disposition for DNS-rebinding work
already recorded in the focused Fedify security review.

## Dispositions

- PostgreSQL key-value expiry cleanup: no direct port. Fedify's Postgres KV
  store owns a partition/inheritance-aware table and needs a bounded,
  serialized expiry sweep. Unfathomably does not use that store or have the
  same table contract. Our janitor's bounded maintenance patterns are the
  relevant local lesson; copying Fedify's SQL would be incorrect.
- Request-scoped signature-check coalescing: no new change. The BE already
  coalesces successful public-key document retrievals through its cache. The
  new Fedify behavior also distinguishes a temporary null owner result from a
  retained miss across multiple loader contexts in one request. Our request
  pipeline has no equivalent context-loader abstraction, and caching transient
  negative fetch results would weaken retry behavior. No safe, useful port was
  identified.
- Trace-summary reconstruction: not applicable. Fedify's span exporter
  derived trace summaries from retained span records to avoid stale counts and
  missing summaries after partial writes. The BE has no matching per-trace
  record/summary store; PromEx metrics are not interchangeable with that data.
- DNS-rebinding SSRF changes: relevant but already covered by the separate
  focused security review and BE public-address/HTTP regression work. Do not
  duplicate the port or claim this release newly supplied it. Fedify's Deno
  `[::]` deployment correction is runtime-specific and does not apply to this
  Elixir service.
- URI-template colon decoding and route-complexity limits: no direct port.
  These changes address Fedify's configurable URI-template router. The BE uses
  fixed Phoenix routes and does not dispatch inbound ActivityPub through that
  template mechanism.
- NodeInfo CLI favicon SSRF protection: not applicable to the service runtime.
  The BE does not run Fedify's CLI NodeInfo renderer; its remote fetch safety is
  governed by the existing Pleroma HTTP policy.
- Remaining changes are release metadata, package/runtime compatibility,
  documentation, examples, and tooling updates without a matching BE behavior
  to port.

## Result

No additional BE or FE source change is justified by this head after the
overlap checks above. This head is reviewed for current-patch purposes; it is
not counted in a cumulative matrix numerator until the exact saved-head SHA is
joined against the prior receipt ledger.

Primary source: [Fedify 2.4.5 saved-head patch](https://github.com/fedify-dev/fedify/commit/4648c04e91cb2911fb5dc740c887476d11db6f9c.patch).
