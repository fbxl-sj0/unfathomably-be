# Current matrix-head patch review, 2026-10-23, Batch 11

This batch continues the current-head review lane. It does not modify or merge
counts with the legacy API/UI ledger. The saved current-head delta still needs
an exact-SHA join before remaining-work totals change.

## Reviewed patch

### Hollo opt-in Markdown extensions

- Commit: `2837c6e40e35afe16657ba4e4301efb2208e794f`
- Primary patch: <https://github.com/fedify-dev/hollo/commit/2837c6e40e35afe16657ba4e4301efb2208e794f.patch>
- Hollo adds ten opt-in local-post extensions, including footnotes, definition
  lists, ruby, task lists, and math. The implementation includes bounded
  MathML generation, an HTML-sanitizer update, repeated-render ID handling,
  and an explicit warning that receiving software may simplify the markup.
- Disposition: defer an Unfathomably port. The extension proposal changes the
  stored HTML and parser/security surface across local compose, server
  rendering, inbound ActivityPub sanitization, and the FE. Math formatting
  references FEP-dc88, which remains a draft; implementing it here would need
  an explicit opt-in contract and independent resource/XSS limits plus
  cross-client wire tests. The remaining formatting extensions are useful
  local authoring ideas, but this commit does not establish interoperable
  behavior across the matrix.

## Qualification and deployment

- No product source or changelog was changed in this batch.
- No tests, build, or deployment were run. This is a product/security-boundary
  disposition, not a claim that the candidate has been implemented.
- Keep the Markdown extension proposal as a deferred candidate and continue
  with the remaining unique current-head commits.
