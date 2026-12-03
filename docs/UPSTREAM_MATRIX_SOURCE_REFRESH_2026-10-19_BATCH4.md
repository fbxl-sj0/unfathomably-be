# Upstream Matrix Source Refresh - 2026-10-19 Batch 4

## Scope

This batch compares newly observed matrix commits with the canonical
Unfathomably BE implementation. It records source-head checks separately from
patch reviews and does not treat a release note or commit title as proof that a
particular defect exists locally.

## Findings and dispositions

- Funkwhale 2.0.12, released on 2026-10-15, lists OAuth scope validation as a
  security fix. The upstream patch itself was not retrievable from the
  available project API, so this audit does not claim to have reproduced that
  exact defect. Canonical BE already checks requested scopes against the
  registered application's allowed scopes and restricts admin scopes to
  active staff. The review did reveal that malformed non-string entries could
  raise during hierarchical scope comparison. Scope matching now ignores
  malformed entries, and the regression test requires them to fail closed.
  See the [Funkwhale 2.0.12 changelog](https://docs.funkwhale.audio/develop/changelog.html).
- NodeBB commit `31f883f948d1` returns a specific pending-registration error
  when credentials match a queued account. Canonical BE already exposes the
  `approval_pending` state in both browser authorization and token exchange
  error handling, so no parallel response path was added.
  [NodeBB commit](https://github.com/NodeBB/NodeBB/commit/31f883f948d1).
- Hubzilla commit `a0f6f8a33ff5` accepts person icons represented as `href` or
  an array-wrapped object. Canonical BE already normalizes the `Link`/`href`
  actor form, with a federation regression case asserting the stored avatar
  URL. No duplicate normalization was added.
  [Hubzilla commit](https://framagit.org/hubzilla/core/-/commit/a0f6f8a33ff5).
- Hubzilla commits `90abe130676b`, `0dee932e053a`, and `d6052cb12b26` adjust
  channel timeline predicates and ordering. The source query is based on
  Hubzilla's `item`/`abook` schema and profile-specific SQL; the changes do not
  map safely to our PostgreSQL activity/timeline query and keyset cursor
  contracts. No SQL was transplanted.
- GoToSocial's 2026-10-14 search overhaul (`49d891062d74`) adds per-field FTS
  indexes and a large query-operator surface for both SQLite and PostgreSQL.
  The matrix continuation already records its patch review: canonical BE uses
  PostgreSQL full-text search plus optional Meilisearch, so adopting its
  separate indexing design would add redundant schema and maintenance cost.
  No duplicate search implementation was added.
  [GoToSocial commit](https://codeberg.org/superseriousbusiness/gotosocial/commit/49d891062d746a17654f364b3b914b72bd393104).
- Mobilizon's September media-downloader change raises timeouts and adds
  retries. Canonical BE already queues media-proxy warming asynchronously,
  rather than waiting on remote media in the incoming federation pipeline.
  Increasing synchronous timeouts here would make inbox processing less
  resilient, so the existing asynchronous boundary is retained.
  [Mobilizon repository](https://framagit.org/framasoft/mobilizon).

## Change made

Hierarchical OAuth scope matching now ignores malformed non-string entries and
returns an empty match for malformed containers. The application-level
validator consequently rejects those requests as unsupported scopes instead
of raising a server error. Valid scope matching and ancestor semantics are
unchanged.

## Accounting

The agreed matrix remains 52 behavior lanes and 53 source-census entries, with
FediGroups retained as a hosted-service lane whose implementation source is
unverified. This batch adds patch dispositions but does not establish a
reconciled whole-matrix patch-review numerator; overlapping source-head checks
must be deduplicated against the existing refresh ledger before reporting a
progress total.
