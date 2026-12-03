# Native instance-information workflow comparison

This checkpoint applies Funkwhale's
`3d2c8aa895b001f57baabf20d59c37b4cb153c35` lesson: published server settings
should be visible directly, not hidden behind a modal.

The native `/info` page gains compact public registration policy, version,
post/poll limits, per-file image/video upload limits, advertised translation,
and advertised additional-network facts. The default About page links to it.
Existing typography and configured theme colors are retained; there is no new
panel background. Loading/error states do not display default registration
policy as if it were fetched metadata. Unknown or invalid numeric limits are
omitted rather than formatted as misleading quotas. Existing v1-to-v2 metadata
adaptation is reused.

There is no public generic anonymous-audio switch, total media-storage quota,
or explicit allowlist-enabled bit in the normalized native API. Those peer
fields are not invented from defaults, software names, or individual blocked
domains. Per-file upload limits are not presented as total storage quotas.

The remaining visual portions have distinct native counterparts:

- Artist credits are comma-separated text, not peer flex children requiring a
  larger gap. A regression case protects separation of multiple credits.
- Album links retain their destination and readable title without an external
  icon decoration. A regression case covers the rendered link.
- Federated audio items render playable entry cards rather than the peer's
  generic table header. The peer's 64-to-48-pixel table-header repair is not
  transplanted onto unrelated native cards.
- Native information headings use existing shared Text/Column components, not
  the peer's section-icon component. No parallel icon abstraction is added.

Focused qualification evidence is recorded under `native-api-ui-085`; no
consolidated release, live deployment, complete federation matrix, or full-page
browser soak is claimed by this document. Gancio downstream action contracts
and the remaining matrix comparisons still require completion.

<!-- end of UPSTREAM_MATRIX_NATIVE_SERVER_FACTS_2026-10-05.md -->
