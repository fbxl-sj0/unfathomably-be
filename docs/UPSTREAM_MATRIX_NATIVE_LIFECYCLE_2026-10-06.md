# Native lifecycle and dependency comparisons

## Frontend repairs

The paired frontend now re-evaluates anonymous public and local streaming when
the advertised permissions change without a new URL or OAuth token. An explicit
grant can open the permitted stream; revocation closes it. Local permission
does not grant access to the federated public stream, or vice versa.

Reused scrollable lists now keep a separate viewport record for each cache key.
The departing list saves its own position and cancels pending measurements.
The incoming keyed Virtuoso viewport is remounted so its initial restoration is
actually applied. Unkeyed lists do not populate another list's cache.

Canonical frontend owners:

- `src/api/hooks/streaming/useTimelineStream.ts`
- `src/api/hooks/streaming/native-feed-lifecycle.workflow.test.tsx`
- `src/components/scrollable-list.tsx`
- `src/components/scrollable-list-key-lifecycle.test.tsx`

Scoped qualification passes 82 cases across twelve explicitly required test
files, including six new lifecycle cases. Strict lint passes all four changed
owners. The qualification runner rejects missing or duplicated test files,
empty suites, failed cases and required skips. These are focused tests, not
whole-release, real-browser or HA deployment proof. The previously recorded
backend audience tests were not rerun for this frontend-only repair.

## Gancio dependency comparison

Primary commit: [960a571](https://framagit.org/les/gancio/-/commit/960a571c1ad7ab4e7e6562029169225b2d329f1c).

The complete first-parent package patch and raw old/new lockfiles are retained.
Strict YAML parsing identifies one duplicate old snapshot key,
`json-canonicalize@3.0.0`; its two values are identical. The new lockfile parses
strictly without this error. Neither lockfile is imported into Unfathomably.

The comparison identifies 167 shared hoisted installed packages. The other
changed names are not evidence of absent nested dependencies. A full local
dependency inventory and vulnerability audit remain required.

Several shared owners already meet or exceed the peer's versions, including
DOMPurify, Zod, TypeScript ESLint, Vite and Vitest. The installed Autoprefixer
10.5.4 and PostCSS 8.5.26 are behind the peer's 10.6.0 and 8.5.28. The peer also
has an esbuild 0.28.2 owner, while the inspected local owner is 0.28.1. These
differences remain part of the compatible dependency refresh, not a completed
upgrade. The installed React ESLint plugin excludes ESLint 10 from its peer
range, so the peer's ESLint 10.10.0 cannot be adopted blindly.

## Wanderer release aggregate

Primary commit: [a93566b](https://github.com/open-wanderer/wanderer/commit/a93566bcd055e5a0a2c2a849cad2f6544fb8f579).

The complete first-parent diff was recovered without cloning the repository.
Its SHA-256 matches the earlier retained aggregate:
`15184250cfa11bfc0fe27f319cfa17cf9b152cec9f34ace0aa32da8c81d0efdb`.
It contains 305 file blocks. Recovering or indexing those blocks is not a full
patch-level review.

This pass reads ten selected workflow blocks covering calendar/date-range
selection, list sharing, route descriptions, list pagination, upload/API
validation and route filtering. Useful contracts include complete UTC-day
filters with an exclusive next-day upper boundary, path-authoritative multipart
updates, explicit rejection of misnamed file fields, and retaining separate
local-private sharing policy. Native comparisons and implementation for these
contracts remain open. Earlier qualified route-file metadata repairs remain
recorded separately; they do not close the release aggregate.

## Fedify qualification contract

Primary commit: [e12efd6](https://github.com/fedify-dev/fedify/commit/e12efd6328281ae40169d25cc63bfa0a41cdd10c).

The portable harness validates exact expected test registration and fails
required skips instead of accepting a successful process with missing coverage.
The twelve-file focused runner for this checkpoint applies that contract.
The broader native comparison remains open until matrix and browser/page
qualification have equally explicit inventories and skip policies. Bun and
Workers themselves are not prerequisites for this Elixir/React application.

## Evidence and remaining gates

Evidence is retained under `unfathomably-matrix-tiered-20261002`:

- `native-127-final-owner-index.json`
- `native-127-combined-manifest.json`
- `native-127-combined-qualification.json`
- `native-127-combined-test-results.json`
- `native-127-gancio-lock-graph.json`
- `native-127-gancio-installed-comparison.json`
- `native-127-secondary-primary-recovery.json`
- `native-127-wanderer-selected-workflows.json`

The Iceshrimp.NET bite-route and emoji-import patches still lack valid primary
patch access: the official attempts returned login HTML and the mirror returned
404. They remain open rather than being judged from their subjects.

Full retained matrix comparisons, consolidated tests/types/strict builds,
dependency/vendor security gates, foreign protocol and migration/concurrency
proof, B-before-A deployment and ten-minute authenticated/anonymous page soaks
remain required. This checkpoint does not update the live HA nodes.

<!-- end of UPSTREAM_MATRIX_NATIVE_LIFECYCLE_2026-10-06.md -->
