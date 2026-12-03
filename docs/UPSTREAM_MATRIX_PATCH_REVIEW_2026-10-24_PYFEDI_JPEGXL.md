# Upstream Matrix Patch Review: Pyfedi JPEG XL

## Candidate

- Upstream: `rimu/pyfedi@4eea6189080caae82a4f5296cd490edbab8c823f`
- Ledger row: 632
- Subject: `jpegxl`
- Primary diff SHA256 recorded in the prior source review: `7a83b99917ca5af8d9d0d25793d901e9b3fe1f54ae6a1ff2bfa456ee1c5bb38b`
- Original disposition: `jpegxl_decoding_proxy_and_browser_contract_stage4_open`
- Prior assessment: `UPSTREAM_MATRIX_LEGACY_OPEN_SLICE_2026-10-23_NEXT5.md`

The upstream change installs a Pillow JPEG XL plugin, adds `.jxl` to its image
extension list, and records the plugin dependency. It establishes a concrete
decoder and file-classification change for Pyfedi. The native implementation
uses the existing FFmpeg media pipeline rather than importing the Python
dependency or copying its extension-list design.

## Native ownership and behavior

- `lib/pleroma/web/federated_target.ex` recognizes `.jxl` RSS enclosure URLs as
  `image/jxl`.
- `lib/pleroma/web/media_proxy/media_proxy_controller.ex` handles both
  `image/jxl` and generic MIME responses with a `.jxl` path through its preview
  path.
- `lib/pleroma/helpers/media_helper.ex` finds an FFmpeg executable exposing the
  `libjxl` video decoder, caches that selection, and returns a bounded JPEG
  preview. It leaves video thumbnail selection unchanged.
- Invalid options, unsupported decoders, malformed data, and conversion errors
  keep the signed media proxy fallback available.

The preview path limits remote input bytes, decoded pixel area, requested
dimensions, execution time, scratch space, and output size. FFmpeg runs through
the existing read-only media sandbox. RSS imports retain the source URL and
`image/jxl` attachment type.

## Qualification

- `mix format --check-formatted` passed for the helper and focused test module.
- The focused JPEG XL module passed **5/5** tests in isolated BE QA result
  `/var/tmp/unfathomably-be-native-api-ui-filtered-qa-20261024T034103Z/results/jpegxl-preview-focused-20261024T044218Z`.
- Coverage includes valid byte sniffing and extension mapping, preview output
  for both declared and generic remote MIME, signed-proxy fallback for
  malformed JPEG XL bytes, and an extension-only RSS enclosure imported as an
  image attachment.
- The QA guest's `/usr/bin/ffmpeg` reported version `6.1.1-3ubuntu5` and listed
  `libjxl` as a video decoder. `/usr/local/bin/ffmpeg` did not list that
  decoder; the test passed after the helper searched for a capable executable.
- Final test log SHA256:
  `91f0c28dd01d01b5f49ff29a0d8f593dec20f6c4f675d9b2984546be33e25733`.
- Candidate source hashes: `media_helper.ex`
  `C6E29F77235AFE64A4696F803ACCC8467FCE086356F450B1651548A702CE4592`;
  `jpegxl_preview_test.exs`
  `4C77C10DFA5E0B2C0C5B5833C92A1A2BAAAB18663729469B6DE5631A6658B0C4`.
- The focused runner verified source parity outside those two pinned deltas,
  including the shared group cursor test at SHA256
  `32272920AA48F98169279C136F18CD2710F54B4862304B0E5F1BD1158A378D8D`.
  Cleanup verified the private test database was dropped, PostgreSQL stopped,
  and the original test secret was restored.

## Disposition

`native_jpegxl_remote_preview_current_source_scoped_qualified_release_pending`

The decoder, MIME recognition, preview response, malformed-input fallback, and
RSS attachment behavior are now covered in the current native source. This is
a scoped candidate disposition, not a claim that the full BE/FE release gates
or live deployment passed. The broader BE suite was not rerun after this
focused qualification; the FE browser and full-suite qualification also remain
pending. No production node changed.
