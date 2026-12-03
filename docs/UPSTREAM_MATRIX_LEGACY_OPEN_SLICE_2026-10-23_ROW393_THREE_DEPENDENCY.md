# Historical Matrix Ledger Slice: Manyfold Three.js Patch Update

Date: 2026-10-23

Scope: historical ledger row 393 only. No current-head patch batch was reviewed.

Canonical ledger: UPSTREAM_MATRIX_WINDOW_2026-10-01.csv (1,412 data rows).

## Disposition

- Row 393: Manyfold manyfold3d/manyfold, commit 007102543e2a295d9fa4306ad3f5d5d1c5d714ad.
- Upstream primary diff changes the runtime three package from ^0.186.0 to ^0.186.1 in package.json and yarn.lock, with no application source changes.
- Unfathomably FE already declares three 0.186.1 and resolves three@npm:0.186.1 in its lockfile.
- Disposition changed from shared_three_pair_updated_qualification_open to dependency_version_already_current_closed; no product change was required.

Primary evidence: https://github.com/manyfold3d/manyfold/commit/007102543e2a295d9fa4306ad3f5d5d1c5d714ad.diff

## Accounting and continuation

- Data rows: 1,412.
- Explicit _open rows before/after: 15 / 14.
- Rows not ending in _open before/after: 1,397 / 1,398. This is a ledger suffix count, not the overlapping Native API/UI revalidation tally.
- Earlier high-water row 1,344 is not a sequential resume cursor: lower-numbered _open rows remain.
- Next deterministic open row: 280.
- Remaining explicit-open data rows: 280, 288, 425, 462, 555, 556, 557, 632, 653, 715, 773, 811, 1082, 1344.

No application source, changelog, FE/BE release artifact, current-patch state, or deployment was changed. No tests were needed or run for this no-op dependency disposition.