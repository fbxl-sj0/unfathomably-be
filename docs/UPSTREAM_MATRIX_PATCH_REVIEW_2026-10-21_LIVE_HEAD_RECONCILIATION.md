# Application Matrix Live-Head Reconciliation

Review date: 2026-10-21

This receipt resolves current-head references that remained open in the
October 21 matrix pass. It is not a review of the historical SHA ledger or the
Native API/UI candidate ledger; those scopes overlap and must not be added to
this head count.

## Exact head reviews

- BookWyrm `45c86b12d3475e1a0a52ccd25d40b1973a41f367`: the merge changes
  locale catalogs and trims whitespace in the manual-merge translation block.
  No user-visible workflow or ActivityPub behavior changes. No local patch is
  indicated.
- Manyfold `16887d2bc5c0a6eabe43aeaa17cc7a879f54b197`: only `Gemfile.lock`
  changes, updating the Ruby `nanoid` gem from 2.0.0 to 2.0.1 and its checksum.
  The FE's `nanoid` dependency is an npm package on a different major line, so
  this gem update is not applicable to the BE or FE.
- Pleroma `687fa6e1b222ec3ebd1d7eb400b579ea86333312`: current `develop` head
  remains a documentation merge about installing Erlang with mise. No runtime
  behavior to port.
- Iceshrimp.js `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`: the official API
  confirms the release head already covered by
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_ICESHRIMP_CURRENT_HEAD.md`. The
  existing review covers the intervening runtime/security changes and their
  local dispositions; this head adds no new patch to select.
- Wanderer `298d3369354862d96bd1f769880a047ca90e2b2e`: the official `dev`
  branch still matches the previously reviewed head. Its year-round
  notification behavior has no demonstrated local defect requiring a port.
- Mastodon `27ecbb008640d06fe028d45efca7d6c11279c417`: the exact live delta is
  recorded in `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_MASTODON_LIVE_DELTA.md`.
  It surfaced the missing visible media-only control in the local community
  timeline; that FE control, persistence, regression test, and FE changelog
  entry were implemented and the focused test and file-scoped ESLint passed.

## Previously unresolved ref

- Funkwhale's official `dev.funkwhale.audio` GitLab API returned HTTP 502 in
  the earlier attempt, so no stale mirror was substituted. A bounded official
  API request on 2026-10-21 later resolved the `develop` head and its recent
  commits; see the Funkwhale disposition below.

The earlier scoped current-head pass recorded 46/50 refs with four open. This
receipt resolves Manyfold, Pleroma, and Wanderer among those four. At the time
of this receipt Funkwhale was the remaining unavailable ref; the subsequent
official API recovery below resolves it, making that scoped lookup set 50/50.
Iceshrimp.js endpoint availability was tracked outside that denominator and is
also resolved against its official API. Keep these lookup counts separate
from the 46 platform names, 52 runtime lanes, 1,412 historical SHA rows, and
206 Native API/UI candidates.

## Primary source references

- BookWyrm: <https://github.com/bookwyrm-social/bookwyrm/commit/45c86b12d3475e1a0a52ccd25d40b1973a41f367>
- Manyfold: <https://github.com/manyfold3d/manyfold/commit/16887d2bc5c0a6eabe43aeaa17cc7a879f54b197>
- Pleroma: <https://git.pleroma.social/pleroma/pleroma/commit/687fa6e1b222ec3ebd1d7eb400b579ea86333312>
- Iceshrimp.js: <https://iceshrimp.dev/iceshrimp/iceshrimp/commit/2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9>
- Wanderer: <https://github.com/open-wanderer/wanderer/commit/298d3369354862d96bd1f769880a047ca90e2b2e>
- Mastodon comparison: <https://github.com/mastodon/mastodon/compare/4f6c5afd1d7e71437ba50a3e4ef2c620987acc0d...27ecbb008640d06fe028d45efca7d6c11279c417>

GoToSocial's same-origin lesson also produced a BE correction: normalize the
DNS authority host to an IDNA A-label before strict `URI.new/1` validation.
The correction preserves the existing scheme, effective-port, IPv6, and
redirect-migration boundaries. A six-case source smoke passes; the full ExUnit
file remains unqualified because the Windows Mix build cannot compile the
`majic` dependency (`arpa/inet.h` is unavailable). The FE change is the
Mastodon-inspired community media filter documented above.

## Funkwhale official head and recent commit disposition

- Official GitLab API response on 2026-10-21 resolved `develop` to
  `09016b286c5ef876d1615b403783d4a8f7afa963`, dated 2026-10-20. The head is a
  Persian Weblate translation update.
- The five commits since 2026-10-14 were reviewed by exact SHA. Two are
  translation updates, one is a changelog-only commit, one is a version and
  changelog update, and `cf59a66aec5071d6fbc7a2fd379792f84e3b8b62` adds
  OAuth scope validation plus a data migration that deletes pre-existing
  non-admin applications with elevated scopes.
- No source change is selected. Canonical BE `Scopes.validate_user_scopes/2`
  rejects admin scopes for anonymous, inactive, or ordinary users, and
  `Token.create/3` rechecks the current role before issuing a token. The
  existing `admin_scope_permissions_test.exs` covers those issuance cases, so
  storing an app with a requested scope does not grant authority. The
  destructive migration is not needed for this authorization model.
- The source comparison and tests were inspected but not executed in this
  reconciliation.

Primary sources:

- Funkwhale `develop` head:
  <https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/09016b286c5ef876d1615b403783d4a8f7afa963>
- OAuth scope patch:
  <https://dev.funkwhale.audio/funkwhale/funkwhale/-/commit/cf59a66aec5071d6fbc7a2fd379792f84e3b8b62>
