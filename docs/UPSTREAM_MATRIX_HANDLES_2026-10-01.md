# Matrix audit continuation: custom handles and Manyfold

## Scope and status

The full matrix audit remains in progress. This checkpoint records specific
patch-level findings, not completion of every source or every screened commit.
Qualification evidence is recorded below. Rolling deployment evidence is
maintained in the continuity ledger; this document is not a full-matrix
completion declaration.

## Ghost ActivityPub: independently verified custom handles

Reviewed [a13451005deb](https://github.com/TryGhost/ActivityPub/commit/a13451005deb).
Ghost checks a custom handle's domain independently before accepting its
relationship to the actor host. It also checks both domains for user blocks.

Local adaptations:

- Require the claimed domain to confirm the exact subject and a nonempty,
  matching ActivityPub actor link, with no further delegation.
- Check both the stored handle domain and actor host in timeline, stream,
  notification and account-search filtering.
- Preserve the existing explicit-follow exception for domain blocks.
- Add regression coverage for mismatched actors, unavailable confirmation,
  missing actor links, third-domain delegation and the affected user surfaces.

The existing actor refresh flow already retains a verified nickname when a
refresh cannot supply authoritative identity. No new identity schema is needed.

## Qualification

- The discovery, search, notification and streaming regression run passed
  220 tests, with two explicitly excluded tests.
- After the SQL-plan correction and obsolete-branch removal, the focused
  identity, discovery and HTTP-signature run passed 52 tests.
- After lint corrections, both new regression suites passed all ten tests
  with warnings treated as errors.
- Changed Elixir files were formatted; warning-as-error compilation passed.
- Strict Credo comparison using the project's checks found no new findings:
  the seven pre-existing modules have 66 baseline findings, unchanged by this
  patch. This is not a claim of clean repository-wide default lint.
- Read-only PostgreSQL EXPLAIN caught and corrected a users-table scan in the
  initial timeline filter. The revised scalar lookup uses users_ap_id_index.

There are no frontend changes or database migrations in this slice.

## Post-deployment findings

Source parity and basic health did not detect a missing generated Floki lexer
in social-b's production dependency build. Actual profile and status requests
returned 500. The repair rebuilds that dependency and adds a functional selector
probe to startup requirements, with a standalone no-start deployment check.

An application restart also exposed a streaming registry race: the registry
could already be replaced when the exception handler checked its state. A
bounded retry now delivers through the replacement without treating unrelated
argument errors as teardown. The regression also proved the old guard used a
different spelling of the registry module than the actual exception message.

The runtime regression run passed 85 tests with one excluded. The final
startup-check and registry suites passed 16 tests after lint refinements.
Warning-as-error compilation and the standalone no-start probe passed; strict
lint comparison found no new findings against the 83-finding legacy baseline
for the expanded affected-file set. The updated deployment skill was validated
and now requires the production probe and real HTML status/profile requests.
Second-rollout results are recorded in the continuity ledger.

## Manyfold: complete pagination, scoped patch review

The September 23-30 window contains 118 commits: 13 through September 25 and
105 from September 26 onward. This is a title-screening count, not 118 claims
of patch-level review. Dependency and merge commits dominate the later window;
the activejob-unique candidate was already reviewed in the previous checkpoint.

Reviewed [99a44e368237](https://github.com/manyfold3d/manyfold/commit/99a44e36823772586e0f8cefca4d704c138090b3)
and its [test follow-up](https://github.com/manyfold3d/manyfold/commit/adcac5a4478c9390d0df3e91431e929c7ec0031c).
The Duet adapter uploads G-code to a configured physical printer and can start
printing. It is not an ActivityPub model-upload or discovery feature.
Unfathomably has no printer credential/device subsystem, so importing that
workflow would add unrelated hardware control rather than improve federation.

<!-- end of UPSTREAM_MATRIX_HANDLES_2026-10-01.md -->
