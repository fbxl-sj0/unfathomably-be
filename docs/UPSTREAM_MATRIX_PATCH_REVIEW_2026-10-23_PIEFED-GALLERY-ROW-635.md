# PieFed gallery row 635: ordered multi-image workflow

- Project: PieFed (rimu/pyfedi)
- Commit: 449ffac0d9460419963c56d924abba31e5545e73
- Subject: gallery posts
- Upstream diff SHA-256: e7b2508e496807e20521995cd9281675c7a2e08f33ada95c537e13a9b07dede
- Primary source: https://codeberg.org/rimu/pyfedi/commit/449ffac0d9460419963c56d924abba31e5545e73.diff
- Disposition: the gallery interoperability behavior is already covered locally; no runtime BE or FE patch is required.

## Patch boundary

The reviewed gallery wire change serializes gallery images as an ordered
ActivityStreams attachment list of Document objects, carrying each image URL,
alt text in name, and dimensions. The upstream commit also changes unrelated
administration, image-classification, and federation-access behavior. Those
unrelated changes are not part of this disposition.

In particular, do not copy its removal of per-author blocked-instance checks,
its external image-classification endpoint, or its heuristic image policy.
Those have separate privacy, moderation, and failure-mode consequences.

## Local comparison

- BE attachment normalization bounds remote lists at 100 entries, processes
  the accepted list in source order, and maps attachment name and summary text
  into the normalized description.
- BE status creation resolves media IDs in the supplied order and applies the
  matching alt-text descriptions without replacing existing descriptions when
  the input is missing or malformed.
- FE compose state stores attachments in an ordered list and supports explicit
  media reordering. The post gallery and lightbox retain the original list and
  selected index; image descriptions are rendered as alt text.
- Existing BE and FE tests cover the normalization, description, ordering, and
  gallery-index behavior. This receipt adds one regression for PieFed's exact
  ordered Document list shape, including name, width, and height fields.
- PieFed's replacement-media implementation deletes old media before it has
  fully validated replacement uploads. That ordering is not copied; the local
  upload-by-ID flow keeps validation and media association separate from
  destructive file cleanup.

## Qualification

The focused backend test was attempted on 2026-10-24 with
`mix test test/pleroma/web/activity_pub/transmogrifier_test.exs:1262`. The
initial Windows invocation could not find `uname`; a temporary Git-for-Windows
tool path and `Z:` drive mapping resolved that shell/path issue. Compilation
then stopped in the `majic` native helper because the Windows compiler lacks
the POSIX `arpa/inet.h` header. The test itself did not execute, so runtime
qualification remains pending on a supported Linux build environment.

No runtime source or production node was changed for this qualification
attempt. The frozen historical CSV remains untouched; this receipt records the
existing implementation and the outstanding test-environment limitation.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-23_PIEFED-GALLERY-ROW-635.md -->
