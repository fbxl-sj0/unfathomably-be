# Unfathomably: native event workflow audit

File: `UPSTREAM_MATRIX_GANCIO_EVENTS_2026-10-04.md`

Purpose: record the native adaptations from Gancio's geocoding-test and event
HTML-negotiation comparisons. This document owns the implementation rationale,
scoped test results, and remaining qualification boundaries. It is not a release
certificate, deployment receipt, or claim that other geocoding providers have
been completely audited.

## Primary comparisons

- Gancio `d201a05368fd48fd2672edf4f331cf68073315f9` mocks geocoding requests so
  its CI does not contact Nominatim. The complete comparison was recovered and
  reviewed in checkpoint 069. Native tests now use encoded JSON in `Tesla.Env`
  responses, run against private PostgreSQL, and capture request URLs in the
  test process. The additional provider and API repairs below arose from the
  native comparison, not from copying a Gancio implementation.
- Gancio `97060e7ab14e8decca6bb9be06c965a797bbac3e` redirects federated browser
  requests to its event interface. Its complete comparison was also reviewed
  in checkpoint 069. Native redirects now preserve the object visibility check
  while selecting the local event route for Unfathomably FE and Soapbox.

Checkpoint 070 does not count either comparison as newly read evidence.

## Selected venues and provider boundaries

Nominatim query parameters are URI-encoded instead of being concatenated into
the URL. Existing endpoint query parameters are preserved. Provider logging
records the operation and bounded failure category without recording query
text, provider keys, request URLs, or response bodies. Thirteen raw-URL logging
sites in six other providers use the same centralized logger; their request
builders and parser contracts have not otherwise been changed by this batch.

OSM identifiers retain their namespace: `N123`, `W123`, and `R123` identify
different objects. A qualified selection requests only the selected object.
Legacy numeric identifiers retain the node/relation/way lookup fallback.
Coordinates are validated before constructing a point; malformed neighboring
features do not discard a valid result. Missing optional address/name data and
numeric house numbers are accepted safely.

The native lookup boundary validates bounded UTF-8 inputs and provider results.
Nominatim's existing list-returning interface remains the default. Native API
callers opt into explicit provider errors so an outage cannot masquerade as an
empty search or a successful event creation without the chosen venue.

- Invalid search input returns 400.
- Provider unavailability returns 503, including selected-venue create/update.
- A selected location that does not exist returns 422 for event create/update.
- Omitting a location remains supported. A failed lookup does not silently
  mutate an existing event.
- Client input cannot override the configured provider endpoint or key.

The OpenAPI operations declare the affected error responses.

## Event navigation and participation

Local public event HTML requests redirect to
`/@<encoded-local-nickname>/events/<activity-id>` when the configured primary
frontend is Unfathomably FE or Soapbox. Other frontends and non-event objects
retain the legacy notice route. ActivityPub JSON negotiation, disabled
federation behavior, and private-object rejection remain unchanged.

The frontend's pending-participant list uses its own pagination cursor rather
than the attendee cursor. Both list types maintain their own loading state,
reject overlapping requests, release that state after failure, retain the
cursor for a retry, and merge pages without duplicating members.

## Scoped qualification

Checkpoint 070 has 75 unique scoped passes: 65 BE and 10 FE. Forty are new
regressions: 12 provider-boundary cases, 12 native lookup/API cases, six event
HTML/ActivityPub cases, and 10 participation-pagination cases. The 35 existing
BE controls cover search, event location editing, S3 upload behavior, and event
controller behavior. S3 controls are not evidence that an unread Funkwhale
comparison was reviewed.

The frozen old Nominatim provider passes two of the 12 provider regressions and
fails 10. The final wire-assertion recheck passes all 24 geospatial cases. These
rechecks are not added again to the unique test count. Strict native BE
compilation/format checks and FE owner lint with zero allowed warnings pass.
Private PostgreSQL is stopped after qualification.

The FE checks use the same jsdom environment, project setup, aliases, and
globals in a private qualification configuration without production Vite build
plugins. Both normal-config worker-start attempts timed out before executing
tests. That startup issue remains an open release gate; the private-config
passes do not prove it fixed or substitute for the consolidated suite, build,
or browser audit.

## Provenance and remaining work

Some BE before-images were recovered from the preceding isolated QA source.
The initial FE action/reducer before-images were reconstructed by reversing the
declared patch. Neither is presented as an independently captured pre-edit
canonical hash. Direct pre-edit captures exist for the six logging-only
provider edits, OStatus controller, shared HTTP mock, search fixture, and
changelogs. The durable checkpoint retains this distinction.

These implementations remain pending consolidated release qualification and
HA deployment. Remaining checks include the optional error-return type/callback
contract, other providers' query/error behavior, normal FE worker startup,
dependency/security gates, immutable FE build, B-then-A deployment parity, and
the requested per-page browser/backend soak. No production social objects,
accounts, tokens, or database records were written during this qualification.

## Subsequent configuration qualification: checkpoint 071

The unchanged normal configuration subsequently passed the 10 pagination cases
with no errors, but took about 165 seconds end-to-end. This does not establish
the cause of the two earlier worker-start timeouts.

The canonical FE configuration now lazily initializes PWA, copied-asset and
bundle-report tooling outside the explicitly marked Vitest unit-test server.
React, compile-time, HTML and CSP-safety transforms remain present. Ordinary
development runs still initialize the artifact tools. Build runs retain them
even if they inherit `VITEST=true`; `NODE_ENV` or mode alone does not opt out.
No timeout, warning threshold, security transform or error handler was relaxed.

The revised normal configuration passes 20 scoped cases: the existing 10
pagination cases and 10 new context-policy regressions. Strict owner lint passes
with zero allowed warnings. Three real configuration-factory checks also pass
for unit tests, ordinary development and a build with an inherited test flag.
The observed test-process duration is about 24 seconds; this is not a controlled
cold-start benchmark. The first lint attempt's missing test-import extension
was corrected, and its failed evidence remains recorded separately.

These results qualify the focused configuration boundary, not a complete FE
build, parallel/cold-worker stability, the consolidated suites, deployment or
browser soak. The unique total across checkpoints 070 and 071 is 85 test cases:
65 BE and 20 FE. Repeated pagination checks are not counted again.

<!-- end of UPSTREAM_MATRIX_GANCIO_EVENTS_2026-10-04.md -->
