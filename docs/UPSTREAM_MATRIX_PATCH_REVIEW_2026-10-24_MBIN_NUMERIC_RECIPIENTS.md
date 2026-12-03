# Mbin numeric-key recipient interoperability - 2026-10-24

## Upstream finding

Repository: https://github.com/MbinOrg/mbin
Commit: `cf95b04400ffa32a17586ee9e2cdc62151d8e4c1` (2026-09-26).

Mbin's `array_unique()` preserved numeric keys in `to` recipient arrays. When
deduplication left gaps, PHP encoded the sparse array as a JSON object. Mbin now
reindexes the result with `array_values()` in both entry and post factories.

## Local defect and repair

An inbound peer can still send that malformed numeric-key object. Several MRF
recipient helpers accept lists, strings, and ActivityStreams link objects, but
a numeric-key map falls through as an unrelated map and contributes no
recipients. The shared MRF boundary now converts only non-empty maps whose
keys are all canonical nonnegative numeric indexes to lists, sorting by index.
It handles `to`, `cc`, `bto`, `bcc`, and `audience` on the activity and its
embedded object. Link objects, mixed-key maps, empty maps, duplicate numeric
indexes, and noncanonical numeric strings remain unchanged.

Regression cases cover sparse-key ordering at both levels and preservation of
ordinary/mixed-key objects. The backend changelog records this interoperability
fix. The focused test was not run in this pass; the known Windows Mix/erlang.mk
path-with-spaces failure was not retried. No FE or live deployment was changed.

This review covers the exact Mbin commit and the corresponding local MRF path,
not the complete Mbin history. Its exact row-to-CSV join remains part of the
unreconciled current-head inventory.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_MBIN_NUMERIC_RECIPIENTS.md -->