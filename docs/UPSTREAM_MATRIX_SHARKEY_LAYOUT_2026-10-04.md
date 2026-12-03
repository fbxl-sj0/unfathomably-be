# Sharkey native layout and clock comparison

Primary: `2f1b726a80e0db8b5aa6273afb69c578882c1481`, captured complete patch.
Patch SHA-256: `e4ada910d8cb48bf777eebbfa6998d92af42fc32ac0d9d73d569fbe75a9eab6c`.

The upstream change removes a shared idle/render clock loop, updates displayed
clock precision with mounted one-second intervals, and stops prefix/suffix width
polling once the visible affixes have been measured. It is not a React patch.

Native adaptations:

- `useDimensions` subscribes after attachment, owns each element's measurement,
  ignores disconnected callbacks and unchanged sizes, and has a non-polling
  content-box fallback when ResizeObserver is absent.
- The shared textarea measures actual line height/padding, reacts to controlled
  values and width changes, clamps row counts and allows rows to determine the
  height without changing existing static-editor/theme conventions.
- Relative timestamps schedule after committed props/state, preserve the
  ten-second minimum cadence, stop while hidden and disconnect on unmount.
  Malformed dates render an explicit localized fallback without a hot timer or
  an invalid Intl/dateTime call. All presentation props can update normally.

Scope: these are native lifecycle/precision repairs, not a port of Vue clock
widgets or proof that every input/select affix owner has been compared. That
literal affix comparison remains open. Scoped tests do not qualify the complete
release, HA deployment, dependencies or browser page soak. No BE runtime or
ActivityPub behavior is changed by this batch.

## Scoped evidence

48 distinct cases pass: 13 element-geometry cases, 20 editor-sizing cases,
14 timestamp-lifecycle cases and the existing machine-readable time control.
44 are new regressions; four retain existing controls. Strict seven-owner lint
and the corrected timestamp-test owner lint pass with zero warnings.

Frozen original geometry/editor/timestamp owners fail 30 of those same 48 cases
through the normal Vite transforms. Numeric helper controls still use the new
helper because the old editor had no such helper; the baseline does not claim
that every new assertion failed before the repair.

Initial qualification passed 46/48. Two new assertions incorrectly counted all
shared-wrapper timers after unmount. They now check the exact timestamp handle,
queued-callback cancellation and absence of a visibility-triggered restart.
All 14 clock cases pass without changing runtime code or suppressing errors.

The first negative-control config failed at startup through CommonJS interop.
That is preserved as harness failure, not counted as a behavioral negative.
The recovered ESM wrapper loads canonical Vite in its own package context;
all 48 baseline cases execute. Artifacts are in `fe-native-ui-072-proof` under
the external checkpoint state. Full suites/build/dependency/vendor/security,
HA deployment and every-page browser/backend soak remain incomplete.

<!-- end of UPSTREAM_MATRIX_SHARKEY_LAYOUT_2026-10-04.md -->
