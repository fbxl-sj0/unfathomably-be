# Native trail visibility and calendar workflow audit

File: UPSTREAM_MATRIX_NATIVE_ROUTE_VISIBILITY_2026-10-06.md
Purpose: Record applied peer lessons, exact qualification and remaining scope.
This document does not claim a completed Wanderer aggregate or live rollout.

## Primary evidence

Wanderer aggregate a93566bcd055e5a0a2c2a849cad2f6544fb8f579, frozen SHA-256
15184250cfa11bfc0fe27f319cfa17cf9b152cec9f34ace0aa32da8c81d0efdb. Seven additional complete date and remote-cache
blocks were examined, bringing explicit selected coverage to 23 of 305.
The other 282 blocks and remaining native comparisons are still open.

## Applied source repairs

- Received trail discovery treats explicit object recipients as authoritative.
  Only legacy objects with neither to nor cc may inherit envelope recipients.
  Public arrays and strings remain compatible.
- Explicit indexable/discoverable false values are excluded before pagination,
  so hidden routes cannot consume an otherwise visible public result page.
- Date-only route labels retain their calendar day across timezones, reject
  invalid rollover dates, and use the frontend locale. Full timestamps remain
  instants; the native UTC range/filter workflow is not claimed complete here.
- The actual trail panel awaits React Query refetch with throwOnError enabled.
  Its editor can distinguish a committed mutation from a failed view refresh
  without silently dropping the promise or repeating the saved mutation.

## Qualification and correction evidence

- 27 frontend cases in exactly two required files passed with no skips. Four
  changed frontend owners passed strict ESLint. The panel uses its real
  implementation; transport and editor/other child controls are mocked.
- 16 backend cases passed in the real isolated PostgreSQL QA database. The
  existing source/dependency/build/database trees were reused. Compile warnings
  are errors, both changed Elixir files pass formatter checks, and the private
  database is stopped after qualification.
- The first frontend attempt passed 22 of 27 cases. Five failed because this
  checkpoint's test harness omitted the Redux provider used by real inputs.
  The corrected harness uses src/jest/test-helpers.tsx. Failed logs are retained,
  not suppressed. A guessed test-helper path was missing; the actual helper was
  located before use and its frozen capture replaced the invalid metadata.

## Remaining required work

Continue UTC date filtering, immutable private sharing, authority-bound hydrated
cache fallback, deleted/forbidden behavior, update authorization/concurrency and
all remaining aggregate blocks. Do not copy a same-local-ID fallback after
actor resolution failure or a blanket private federation ban. Consolidated
types, strict release checks, dependencies/vendor/security, full protocol and
migration/cache gates, HA rollout and authenticated/anonymous browser soaks
remain pending. No production posts, follows, reactions, DMs or deployments
were performed. No new build/dependency/database trees or full backups exist
for this checkpoint; the backend transfer overlay was 23,773 bytes.

<!-- end of UPSTREAM_MATRIX_NATIVE_ROUTE_VISIBILITY_2026-10-06.md -->
