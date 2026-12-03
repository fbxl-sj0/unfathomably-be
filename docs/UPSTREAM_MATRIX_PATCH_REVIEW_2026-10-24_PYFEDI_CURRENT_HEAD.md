# PyFedi snapshot current-head review - 2026-10-24

Source: [PyFedi commit be8dac4cbd613f1371202386dfaa9b59c3bdc1cb](https://codeberg.org/rimu/pyfedi/commit/be8dac4cbd613f1371202386dfaa9b59c3bdc1cb), dated 2026-10-22.

## Findings

- Empty or falsey `expires` handling is specific to PyFedi's Python dictionary semantics. No matching local defect was established, and silently treating malformed expiry values as absent would be an unsafe speculative port.
- Empty-ID guards avoid a PyFedi SQL query shape that can produce invalid `IN` syntax. The local Ecto query path is different; no equivalent failure was demonstrated.
- Uptime normalization and the emoji replacement `KeyError` handling are API/data-shape safeguards for PyFedi's Python implementation. No corresponding local failure was identified.
- The notification changes prompted a check of local recipient assembly. Local explicit mentions and reply-author notifications are intentional; no evidence showed that ancestor authors are being added accidentally, so broad notification suppression would risk a regression.

## Disposition

No safe direct behavior change was identified for this snapshot head. The exact CSV row-to-SHA join has not been reconciled, so this supplemental review is not included in the provisional 40/53 count. The selected CSV remains the audit authority.

No source, changelog, tests, build, or deployment were changed for this review.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_PYFEDI_CURRENT_HEAD.md -->
## Frozen-corpus count reconciliation

The earlier `40/53` provisional count is superseded by the latest exact joined checkpoint, `47/53`. This supplemental current-head review remains outside the exact count until its SHA is joined against the frozen CSV; the CSV was not changed.
