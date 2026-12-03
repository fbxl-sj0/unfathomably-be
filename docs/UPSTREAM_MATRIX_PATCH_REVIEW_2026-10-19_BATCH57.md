# Upstream matrix patch review, batch 57

## Mutual-aid Shape Trees: image upload compression

- Repository: `reconnexion/mutual-aid.app`
- Commit: [`4071d5de07a7919fe61b39eea823df98f9793ee7`](https://github.com/reconnexion/mutual-aid.app/commit/4071d5de07a7919fe61b39eea823df98f9793ee7)
- Commit date: 2026-10-19
- Subject: `Compress images before upload`
- Review: the upstream helper compresses any oversized `image/*` input by
  drawing it on a white canvas and encoding JPEG. That reduces transfer size,
  but also flattens transparency and discards animation for formats such as
  PNG, GIF, and animated WebP/APNG. Applying that policy broadly would damage
  user media.
- Existing local coverage: canonical FE `src/utils/resize-image.ts` limits
  byte-target recompression to JPEG/WebP, preserves GIF/SVG and other formats
  unchanged for byte-only limits, and falls back to the original when canvas
  encoding is unavailable or fails. `src/utils/resize-image.test.ts` covers
  these format and fallback rules. `src/actions/media.ts` applies the
  instance-advertised image limit before upload and reports an explicit error
  if safe optimization cannot meet it; `src/actions/media-upload-size.test.ts`
  covers the upload/rejection flow.
- Disposition: no source change. The useful upload-size behavior is already
  implemented with stricter media-preservation semantics than the upstream
  patch. Do not convert transparent or animated media to JPEG merely to meet a
  byte cap.
- Qualification: test source was inspected; tests were not executed in this
  review. No FE/BE build, changelog entry, synchronization, or deployment was
  warranted because runtime behavior did not change.

## Audit accounting

- One additional unique commit SHA was patch-reviewed in detail.
- This does not reconcile the conflicting historical source-head counters.
  The matrix still has 52 behavior lanes, and whole-matrix source-head and
  patch-review totals remain separate and unreconciled.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-19_BATCH57.md -->
