# Upstream Matrix Patch Review, 2026-10-23, Batch V

## Mastodon rolling window, Oct 16-22

The official GitHub commits API returned 102 commits after 2026-10-16T00:00:00Z (100 on page 1, 2 on page 2). This is a refreshed observation window, not a reconciled review count: it overlaps the existing 1,412-row historical ledger and prior Mastodon rolling-window receipts. Do not treat the remaining commits as unreviewed until matching all SHAs against the existing receipts.

### New exact-SHA review

- `8d79a28e564195a145b342686943185db9db0c1e`, `Fix partial attachment meta`: Mastodon makes nested attachment metadata optional and guards image/video dimensions and quoted-media duration access. This is a defensive rendering change for legitimate partial remote metadata.
- Unfathomably FE already has `attachmentAspectRatio`, which rejects absent or malformed `meta`/`original` values and accepts only valid positive aspect ratios. The helper is used by both `StatusMedia` and `MediaGallery`; existing unit cases cover malformed nested values. No additional source patch was justified. These tests were not run during this audit.

### Existing reviews, not counted again

- `4c724894e4e3ca89d0ab0eb54edc97b95297654e` (ML-DSA-44 verification) is already dispositioned in `UPSTREAM_MATRIX_REVIEW_2026-10-21_DELTA.md`.
- `8b6f338d5e3df03d05e5ad1797ca8fb553747b85` (remove Mastodon's legacy account private-key column) is already dispositioned in `UPSTREAM_MATRIX_AUDIT_DELTA_2026-10-20.md`.
- `9d7ab532917765467208d3dd9768fe2c70c9f4ea` (tag-feed cursor filtering) is already dispositioned in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_MASTODON_TAG_CURSOR.md` and `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-20_BATCH070.md`.

Only the new partial-attachment-metadata SHA is a new exact-patch disposition in this batch. The 102-commit window remains otherwise unreconciled. No source, changelog, test, build, or deployment change was made.
