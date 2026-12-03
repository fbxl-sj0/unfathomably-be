# Iceshrimp XML escaping patch review

- Upstream: Iceshrimp commit `ba0afc5bacfc4d80a830fdfd38af097b5139e5b5`.
- Upstream finding: map-based XML escaping used first-only replacement and
  could leave later special characters unescaped.
- Local finding: `Pleroma.XmlBuilder` returned text unchanged and escaped only
  double quotes in attributes. WebFinger output uses this builder, so a value
  containing `&`, `<`, or `>` could make invalid XML or introduce markup.
- Disposition: actionable and implemented in the shared XML builder. Text now
  escapes ampersands before angle brackets; attributes additionally escape
  double quotes. This order avoids re-escaping the entities the builder adds.
- Regression: added repeated-special-character coverage for text and attribute
  values in `test/pleroma/xml_builder_test.exs`.
- Qualification: not run in this batch.

<!-- end of review -->
