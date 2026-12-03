# FE dependency advisory follow-up

Review date: 2026-10-24

This receipt records follow-up findings from the Ghost ActivityPub lockfile
review and the FE `deps:check` gate. Yarn is configured with a 10,080-minute
minimum npm release age. That safeguard remains enabled.

## Updated in the canonical FE

- DOMPurify 3.4.16 to 3.4.17, fixing GHSA-cg2g-xh64-v4q7,
  GHSA-mrv2-3pqr-j5jr, and GHSA-c6gr-qvv4-5v3f.
- `undici` 6.28.1 to 6.29.1 and the jsdom `undici` 8.11.2 resolution to
  8.12.2, fixing the applicable EventSource, content-encoding, and SRI issues.
- Zod 4.6.5 to 4.6.7, beyond the 4.6.6 fixed floor for
  GHSA-mrhx-c7xc-m3w5.
- Vite 8.3.2 to 8.3.4, beyond the fixed floor for the reported Vite and
  launch-editor advisories. Vite 8.3.5 was not selected because Yarn quarantined
  it as younger than the configured minimum age.

## Still open

- `fast-uri` 3.1.8 is used by Ajv 8.20.0. OSV lists 3.1.9 as fixed, but it was
  published on 2026-10-19 and is still inside the seven-day age gate. The FE
  keeps the compatible 3.x line; a major override is not justified.
- `serialize-javascript` 7.0.6 is pulled by `@rollup/plugin-terser` under
  `workbox-build`. The fixed 7.1.3 was published on 2026-10-22 and is still
  inside the age gate. This is a build-time path, but its advisory remains
  visible and unsuppressed.
- The latest JSR Nostrify package, 0.46.5, requires Zod `^3.23.8`; the lock
  contains Zod 3.25.76, and the current advisory database reports no patched v3
  release. The BE/FE must not force Zod 4 across that range without proving API
  compatibility. Track this for an upstream Nostrify update or a separately
  qualified compatibility change.
- The dependency gate also reports ESLint 9.39.5 as unsupported. It is not a
  security advisory; changing the major lint toolchain is tracked separately
  from this narrowly scoped security repair.

All residual findings remain visible to the dependency gate. No audit
suppression or age-gate exception was added.
