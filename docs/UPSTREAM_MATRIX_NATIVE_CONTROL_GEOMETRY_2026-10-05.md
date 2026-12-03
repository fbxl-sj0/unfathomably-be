# Native control geometry comparison

This document records a scoped frontend comparison in the ongoing upstream
matrix audit. It does not claim that the release, deployment, federation matrix,
or full-page browser soak has completed.

## Peer lessons and native repairs

- Sharkey `2f1b726a80e0db8b5aa6273afb69c578882c1481`: complete the native
  select-arrow comparison following the earlier input-adornment repair.
  Select padding now uses logical edges, and the arrow follows the select's
  actual `:dir(rtl)` rather than any distant RTL ancestor. Explicit LTR fields
  inside RTL pages and `dir="auto"` remain meaningful.
- Funkwhale `64dde65ad75603c16e7712b23c0906fe78c5864b`: apply the compound
  control lesson to the native copyable field rather than transplanting its
  Vue implementation. The input and copy action share direction, height, and
  outer corner geometry. Logical inner corners stay square, and a nested
  password-reveal button does not inherit compound-button corner rules.
- Funkwhale `6a7835ff6b848d99fb69f0cdb7e99d2a89029bff`: supplement the earlier
  measured-adornment contracts with browser measurements using the project's
  actual Tailwind/PostCSS output. Production input source did not change in
  this checkpoint.

Clipboard request ordering, completion feedback, and disabled-button behavior
are preserved. These repairs do not introduce a palette, backend capability,
or endpoint. The separate Funkwhale server-information workflow comparison and
Gancio downstream activity authorization assessment remain open.

## Scoped evidence

Checkpoint `native-api-ui-084` retains the frozen inputs and raw test reports:

- Seven new select cases and six new compound-field cases pass.
- Fifteen existing clipboard, button-accessibility, and About workflow controls
  pass, for 28 unique current-source cases in total.
- The old owners fail six of the thirteen new contracts. Their seven passing
  cases are baseline controls, not additional current-source passes.
- Strict scoped canonical flat ESLint passes without warning suppression.
- A read-only local Brave fixture measures eight combinations of mobile and
  desktop width, page direction, and sample theme variables. All 80 current
  control measurements and eight adornment measurements pass. The old owners
  show geometry defects in 64 measurements.
- The successful browser run records zero console warnings/errors, runtime
  exceptions, failed HTTP responses, or external/write requests. No production
  account actions were performed. Its private browser profile was removed.

The initial combined Vitest run also had one worker-start timeout, before the
clipboard suite executed. The missing five clipboard controls subsequently
passed alone, using the same source hashes and a thread worker. Both reports
are retained; the first run is not relabeled as clean.

Two unsuccessful browser launches are also retained. The successful run
precompiles the fixture entry and stylesheet before launch without disabling
browser signal collection. The local stylesheet build emitted a PostCSS
missing-`from` warning. That build-tool signal remains a follow-up; zero browser
signals must not be presented as zero build-tool warnings.

## Resource and release boundaries

The checkpoint reuses the canonical dependency tree and existing build caches.
It creates no new full source, build, dependency, or database tree. Scoped
preimages total 621,162 bytes, including the two changelogs. Test-only fixtures
are removed after preserving the small evidence files. Live service source,
database state, and media are not altered by this fixture.

Consolidated tests, types, lint, builds, dependency/vendor/security review,
actual-wire federation qualification, immutable frontend packaging, HA rollout,
and the full authenticated/anonymous browser/backend soak are still required.

<!-- end of UPSTREAM_MATRIX_NATIVE_CONTROL_GEOMETRY_2026-10-05.md -->
