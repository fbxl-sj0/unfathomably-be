# Side-effect boundary qualification: checkpoint 107

Checkpoint 106 left 35 strict findings in the shared ActivityPub side-effect
owner. This follow-up resolves those implementation boundaries before further
peer work; it is not credited as newly reviewing additional upstream commits.

## Functional repair

The deleted quote URI was assigned from `quoteUrl && visible_state?`, whose
result is the boolean visibility decision rather than the URI. A visible quote
therefore passed `true` to the parent counter instead of its object identifier.
Deletion now decrements using the actual URI, and pending, rejected and revoked
quotes do not decrement a count that they were never meant to contribute to.

Five isolated deletion regressions use real stored objects and counters with
only streaming transport mocked. These cover legacy/nil, accepted, pending,
rejected and revoked quote state. They are not production test posts.
Existing production counts affected by the old operand need a bounded
consistency review before any historical repair is claimed.

## Shared boundaries

- Announce counter reconciliation and streaming are explicit, preserving the
  special internal-actor and remote-group duplicate-stream rules.
- Add/Remove share an ordered dispatcher for aggregate feeds, appendable
  collections and reading collections. The first authorized owner wins; its
  write failure cannot fall through to another owner. Group featured/moderator
  collections retain their separate actor-authorization checks.
- Create helpers keep reply/quote accounting, backfill lock ordering, fetched
  history suppression and deferred post-commit streaming separate.
- Native/custom Update handling still precedes ordinary Audio/Video/status
  handling. Unknown recent Updates retain the existing author/age validation
  gate, and stored attachments remain protected from unusable replacements.
- Chat reference ownership uses the resolved sender identity and still emits
  only local participants. Leave counters and native model cleanup retain
  their existing local/origin checks.
- Module aliases and raw-value pipelines replace the strict findings without
  disabling lint rules or deleting useful warnings.

## Evidence and remaining gates

Original-source proof, focused tests, complete strict analysis, formatting,
warning-as-error compilation and private database shutdown are recorded in
`native-107-qualification.json` after qualification completes. The existing
SideEffects, aggregate-feed and quote-lifecycle suites run after all changes.

This is not full signed-router, platform-matrix, frontend/browser, dependency,
vendored-security or live HA qualification. Those gates and the retained peer
comparisons remain open. No frontend runtime change or deployment is claimed.

The existing checkpoint 106 immutable formatter artifact is reused as the
original source; no additional source-tree or build-tree backup is created.
The existing private QA database, dependency tree and build tree are reused.

<!-- end of UPSTREAM_MATRIX_SIDE_EFFECT_BOUNDARIES_2026-10-06.md -->
