# Upstream matrix patch review: Diaspora*

Date: 2026-10-19

## Progress accounting

- Refreshed source heads: 29 of 52 behavior lanes; 23 remain.
- Current `diaspora/diaspora` head observed:
  [`f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5`](https://github.com/diaspora/diaspora/commit/f96527862dc1ba2e5b95c4196efb0d1f0cc4b6e5),
  dated 2026-07-28.
- The latest 100 application commits were screened. Focused diffs were reviewed
  for the federation-library update and the federation retraction refactor.

## Reviewed 2026 changes

- [`89d27283aa3079c23ec43b30388542dff3b8cc78`](https://github.com/diaspora/diaspora/commit/89d27283aa3079c23ec43b30388542dff3b8cc78)
  updates the Diaspora federation Rails, JSON-schema, and test gems from 1.1.0
  to 1.2.0. The separately reviewed
  [1.2.0 release notes](https://github.com/diaspora/diaspora_federation/releases/tag/v1.2.0)
  describe Ruby/Rails compatibility changes only; no wire-protocol change was
  listed.
- [`72bbc3150c37e081b4971a729dfd76e35456bb1e`](https://github.com/diaspora/diaspora/commit/72bbc3150c37e081b4971a729dfd76e35456bb1e)
  moves retraction classes under `Diaspora::Federated` so Rails Zeitwerk can
  resolve constants consistently. Call sites and specs were updated; the
  retraction entity and dispatch behavior were not changed.
- Other screened 2026 items include Rails loading/refactoring, removal of
  unused external integrations, and CI parallelization. No new federation
  behavior surfaced in this source-head window.

## Disposition

The gem update and Zeitwerk refactor do not translate into a safe Unfathomably
patch. They are specific to Diaspora's Rails runtime and the library version
does not advertise a protocol improvement. No code or changelog entry was
made.

This review is limited to the current 2026 source window. It does not establish
that every legacy Diaspora wire edge is covered by Unfathomably's adapters or
that live Diaspora interoperability has been requalified.
