# Boosted-original media policy comparison

## Primary lesson

Pixelfed commit `ed699ff35974e1619f0479a76ea6d53dfd38638e`
(`Lift sensitive and spoiler_text for _pe reblog rendering`) propagates the
original publication's warning fields when flattening a boost. A safe share
envelope must not override the original media policy.

The reviewed primary patch is retained as
`remaining-primary/ed699ff35974e1619f0479a76ea6d53dfd38638e.diff`, with SHA-256
`f00527a9899052b1c98e2d15ed06f49374bab2b1382007070ace2215dfe83676`.

## Native repair

Unfathomably already unwraps the original in `defaultMediaVisibility`, but both
post renderers reset media state only when the outer status ID changed. A
same-ID update could therefore leave previously revealed media visible after
the original acquired a warning or the reader changed their media preference.

Both renderers now use `useStatusMediaVisibility`. Its policy key includes
outer and original IDs, original sensitivity, warning and visibility, and the
reader's media preference. A changed policy uses its current default during
render rather than waiting for a passive effect. Explicit reveals remain
stable across unrelated body edits, and consecutive toggles use functional
state updates. Existing review and show-all semantics are preserved.

No backend federation permission, API response shape, dependency, or theme is
changed by this repair. The backend changelog records companion alignment,
not a backend implementation of this frontend behavior.

## Scoped evidence and remaining gates

- Nineteen new regressions cover the shared hook and both mounted renderers.
- Thirty-one tests pass across four files, including account and media utility
  controls. Obsolete account-store fixtures were removed and asynchronous SVG
  updates are awaited through React `act` rather than suppressing warnings.
- The exact pre-change renderers fail six targeted media-policy assertions;
  the two unrelated-body-edit controls still pass. These are behavior failures,
  not fixture or configuration failures.
- Scoped strict lint, terminal exits and report coverage are captured in
  `native-097-qualification.json`; complete release qualification is separate.
- A legacy mounted renderer still reports a deprecated `componentWillMount`
  component named `cu` and a missing React child key. Their source ownership
  has not yet been established. Both remain explicit investigations; no logging
  or warning checks were disabled.
- Consolidated type, lint, test, dependency/security, build, matrix, HA deployment
  and browser-soak gates remain open. Scoped success is not release completion.

## Resource handling

Qualification reused the canonical frontend dependency tree. Small renderer
and account-test preimages provide original-code evidence. Temporary baseline
configuration and redundant failed-run artifacts are removed after the evidence
is recorded. No additional source/build tree or full database backup was made.

<!-- end of UPSTREAM_MATRIX_BOOST_MEDIA_POLICY_2026-10-05.md -->
