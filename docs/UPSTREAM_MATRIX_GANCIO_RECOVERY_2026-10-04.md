# Gancio primary recovery and legacy key-path repair

This checkpoint recovers missing primary evidence rather than repeating the
earlier FEP-8b32 implementation. It does not complete the whole peer audit or
claim that the accumulated changes have been deployed.

## Primary captures

The `.patch` endpoints returned HTML bot-check pages, even with HTTP 200.
The GitLab API supplied the actual first-parent comparisons:

- [FEP merge, a25ff7f](https://framagit.org/les/gancio/-/commit/a25ff7f10eb712df36cb560ce9afe15afcfd9e90): 29 file entries.
- [Dependency update, 960a571](https://framagit.org/les/gancio/-/commit/960a571c1ad7ab4e7e6562029169225b2d329f1c): two file entries.
- [Named-key lookup, 311f583](https://framagit.org/les/gancio/-/commit/311f583d87bb639c5386712bd5c52d03e1cad5b8): one file entry.

GitLab omitted each oversized `pnpm-lock.yaml` diff. Complete raw lockfiles
were recovered from the commit and its first parent and retained alongside
the API response, with SHA-256 identities. The bundles identify this recovery
explicitly; they do not substitute a fabricated unified diff.

The merge comparison is consolidated into its separately retained signature,
authorization, event, error-display, dependency and adversarial-test candidates.
Consolidation does not close those candidates. Dependency applicability and
the complete HTTP named-key/rotation comparison remain open.

The two Iceshrimp.NET prerequisite captures still return a sign-in page.
Those rows remain open; an HTTP success status is not evidence of source access.

## Native repair

Reviewing key lookup exposed a separate defect in `Pleroma.Signature`.
Legacy key endpoints end in `/publickey` or `/main-key`, but normalization
previously removed every matching occurrence in the path. For example,
`/publickey/actors/alice/publickey` incorrectly resolved to `/actors/alice`.

Normalization now removes exactly one final endpoint suffix. Earlier path
components and queries remain part of the actor identifier, while the key
fragment is removed as before. Ordinary legacy endpoints remain compatible.
This changes discovery normalization, not the proof or inbox authorization
policy, and does not introduce unauthenticated fallback behavior.

## Scoped qualification

The seven new tests were first run against the frozen original helper:
two compatibility controls passed and five regression cases failed. Against
the repaired helper, all 74 selected tests passed, including the seven new
tests and 67 signature, inbox-plug and modern-integrity-proof controls.

The changed Elixir owners passed formatting checks and compilation with
warnings treated as errors. Qualification used an isolated network namespace
and private PostgreSQL fixture on social-b. The fixture was stopped afterward.
No production posts, relationships, accounts or service restarts were created.

Retained checkpoint evidence is under
`unfathomably-matrix-tiered-20261002`, including
`qualification-native-api-ui-068-result.json`, `be-068-proof/`,
`native-api-ui-068-format-copyback.json`, and
`recovered-matrix-primary-068/`.

Consolidated tests, dependency/vendor security gates, HA release qualification
and browser soak testing are still separate outstanding work.

<!-- end of UPSTREAM_MATRIX_GANCIO_RECOVERY_2026-10-04.md -->
