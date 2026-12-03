# BookWyrm catalogue checkpoint, 2026-10-02

## Review boundary

The matrix window remains 2026-09-22T13:59:07Z inclusive through
2026-10-01T00:00:00Z exclusive, using committer dates. All 19 BookWyrm rows
now have an explicit disposition; this does not complete their local workflow
assessments or the 53-source matrix audit.

Five patch reviews were recovered from the September 26, 28 and 30 audit notes
instead of being repeated: 3c92253d7fba, 3988c8767b84, 56950560c994,
ac756ce2775a and 53f663aa0365. Ten additional patches were read. Three related
patches were reconciled mechanically against those reads: 8ccf4910b1e4 matches
89876d15a478 after removing diff index/hunk headers; c738f1527870 has the same
changed lines as c54ef6b0e299; efb9ba4772cd additionally renames FormatChoices,
already reviewed in 89876d15a478. The Crowdin patch changes only 47 Django
locale files: its file boundary was reviewed, not all translated prose.

## Source improvements

The create-book review led to a local catalogue workflow check, not a literal
port of Django templates. The frontend now owns each lookup by backend,
account and Worlds type. A delayed request cannot restore a previous user's
results. Selecting a candidate invalidates any older request, preventing the
result list from reopening after metadata has already been applied.

Catalogue candidates must contain text fields and safe HTTP(S) source/reference
URLs without embedded credentials. Malformed response envelopes produce the
existing visible failure state, rather than pretending the catalogue is empty.
Existing work/edition labels and canonical target identities are preserved.
This does not create catalogue objects, publish reviews or turn shelf updates
into timeline posts.

Relevant upstream sources:
- [Create-book model selection](https://github.com/bookwyrm-social/bookwyrm/commit/53f663aa036531d79a20e6cb547c4e5231453f4f).
- [Explicit JSON catalogue search](https://github.com/bookwyrm-social/bookwyrm/commit/f415a5f470cc52a6f45018513c885aec73c90123). The local backend already uses search.json, with an existing regression asserting that endpoint and checksum-valid ISBN handling.
- [External-link safety](https://github.com/bookwyrm-social/bookwyrm/commit/8089e3b2bafe06c38771e533e8386728814bf29c). The lookup already supplies nofollow, noopener and noreferrer; URL validation adds a separate boundary.
- [Idempotent follow-request rejection](https://github.com/bookwyrm-social/bookwyrm/commit/bc76a31637f71c16bb2afd2f4584dc8aa658661d). Local rejection behavior still requires assessment.

## Qualification

- Node 26.10.0 and the locked Yarn 4.17.0 dependency graph.
- Immutable dependency/cache installation passed; no dependency changes.
- Strict, uncached, zero-warning ESLint passed for both changed source files.
- 42 focused catalogue, discovery and shelf workflow tests passed, including
  18 new request-boundary and malformed-input cases.
- TypeScript checking and the production build passed.
- One frontend artifact is used for both HA nodes; operator configuration and
  prior chunk files are preserved. Deployment and live checks are recorded in
  the retained checkpoint evidence, not inferred from build success.

## Open work

Nine BookWyrm rows retain explicit local assessment gaps: work/edition catalogue
creation and editing, operator data-quality/duplicate workflows, empty admin
actions, administrative filter navigation and duplicate follow rejection.
No authority to merge remotely owned federated book records is inferred from
BookWyrm's local administrative merge UI.

The complete matrix now has 72 explicit dispositions of 1,412 rows, with 1,340
unreconciled or unreviewed rows. Unreconciled does not mean never read; the
retained prior audit notes must be checked before doing another patch read.
The final full lint/dependency/vendored-security gates and every-page ten-minute
browser/backend soak remain due after the remaining implementation work.

<!-- end of UPSTREAM_MATRIX_BOOKS_2026-10-02.md -->

## Catalogue workflow qualification, 2026-10-13

The native1220 Chromium run supersedes the earlier catalogue streaming, shelf
participation and authoring-browser gaps. In the private BookWyrm fixture it
created an author, work and edition through the UI, updated the edition without
changing its identity or parent, received fresh create/update frames in a second
tab, added the edition to a shelf and opened its review composer without
publishing. Status count remained 1; browser warnings/errors/HTTP/WS failures
were zero. The real browser exposed an edition payload defect missed by mocks:
the FE now uses validated reference_url, not fields.work or reference.

Forty-five FE tests, full types, Node26 build, five canonical BE tests including
SQL commit/rollback and selected strict warning/consistency/readability gates
passed. Design/refactoring suggestions remain separate. Actual stock protocol
proof from native1163 is retained; browser checks do not replace it.

Production delivery of this batch, staff-filter browser qualification and global
full-suite/security/every-page-soak gates remain open. The current finite ledger
is ledger-native-api-ui-1221.csv: 1,103 closed and 309 open out of 1,412 owners.

