# BookWyrm native library-quality comparison

## Retained primary evidence

BookWyrm `3c92253d7fba4537f56529171d1f980594de0eac`, the September 25,
2026 data-quality merge, was previously reviewed from its full primary patch.
This continuation uses that retained evidence rather than counting the patch
again. Earlier bounded ISBN/candidate scanning and read-only admin controls
covered part of its diagnostic workflow. The previous note incorrectly treated
safe duplicate merging as a new workflow required by this patch. The official
PR adds invalid-field diagnostics and blocks an existing automatic merger; its
manual-merge templates are unchanged renames, not newly introduced behavior.

## Applicable local workflow

The existing admin maintenance scan now offers a selected-entry review/editor
when the backend advertises `book_library_corrections`. It exposes the reader,
catalogue link and six ordinary, themed presentation fields. The API separates
`admin:read` from `admin:write`, checks current database authority and restricts
corrections to entries owned by local readers.

A correction updates only the selected entry's presentation. Book URI, owner,
shelf, progress, dates and cached remote Book/Edition/Work objects remain intact.
ISBN checksums, UTF-8 byte bounds, HTTP(S) cover URLs and JSON size are validated.
The JSON limit uses PostgreSQL's stored text representation, which adds spacing
to compact JSON. A regression reproduced how the smaller encoder-size check
could otherwise commit an entry that its next bounded preview refused. NUL
text is rejected as bad input, not misreported as database unavailability.
The same advisory key as ordinary library edits and a locked entry row protect
the mutation. The opaque revision covers all stored entry state: relying only
on historical second-precision `updated_at` would miss concurrent edits.

There is no activity publication, notification, catalogue hydration or automatic
merge. A conflict requires explicit reload; failures are not converted into
empty success. Older backends retain the read-only maintenance scan. See
[book-library-admin-quality.md](configuration/book-library-admin-quality.md)
for the operator workflow and API limits.

## Identifier and merge safety

The companion typed-slot repair flags valid ISBN-13 values in ISBN-10 fields
and the converse, including both compact and underscore wire field names.
Malformed fields cannot supply duplicate-candidate keys, while independent
valid fields and explicit generic local overrides remain usable. Imported data
is retained for inspection rather than silently rewritten or merged.

Unfathomably does not automatically merge editions from these candidates. Equal
ISBNs remain review hints, not authority to combine remote identities or reading
state. A new manual/shared-catalogue merger is a separate feature proposal,
not an unimplemented requirement introduced by BookWyrm PR #4194. Consolidated
qualification and deployment of the actual safeguards remain required.

## Qualification boundary

Focused contracts cover real request serialization, read/write scopes, revoked
authority, malformed input, precise identifiers, same-timestamp stale saves,
state preservation, no activity/notification/job creation and private request
lifetimes. Checkpoint evidence records actual results, including failures.
These contracts do not replace consolidated security, matrix, HA deployment
or authenticated/anonymous browser soak gates.

<!-- end of UPSTREAM_MATRIX_BOOKWYRM_LOCAL_CORRECTIONS_2026-10-05.md -->
