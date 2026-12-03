# BookWyrm ISBN-slot and native applicability comparison

## Primary evidence and scope correction

The retained complete primary diff is BookWyrm
`3c92253d7fba4537f56529171d1f980594de0eac` (September 25, 2026).
This continuation does not count it as another newly reviewed commit.
[Official PR #4194](https://github.com/bookwyrm-social/bookwyrm/pull/4194)
and its official changed-file record resolve an earlier scope error: this
change introduces diagnostics and protects an existing automatic merger. It
does not introduce a new manual merge or shared-catalogue editing workflow.

## Changed-hunk applicability

| Peer changes | Native application |
| --- | --- |
| `views/admin/manage_data/problems.py` invalid-slot query | Bounded native ISBN diagnostics now enforce normalized slot length as well as checksum. |
| Permission-protected problem view | Existing `admin:read` report and current administrator authority. |
| Permission-protected automatic-merge blocking action | Native diagnostics never merge; malformed slots are excluded from candidate identity keys. No synthetic mutation endpoint is needed. |
| `manage_data/problems.html` problems, targets and action visibility | Existing themed maintenance report, explicit details, visible errors and capability gates. No disabled merge action without an available operation. |
| Settings layout and `urls.py` problem-view registration | Existing maintenance navigation, advertised feature flags and OpenAPI routes. |
| `views/__init__.py`, empty package initializer and duplicate-view moves | Python package organization is platform-local; native modules already separate diagnostics from corrections and publication. |
| Unchanged renamed confirmation/manual/author/edition/series/work merge templates | Existing peer workflows were moved, not added. They do not require an invented native merger to apply this commit's lessons. |
| Renamed data/merge templates and duplicate view name substitutions | Peer URL/template plumbing follows the move; the native report retains its established routes and components. |
| Split duplicate/manual-merge tests and added problems-view tests | Native regression coverage verifies typed ISBN slots, valid checksums, protected report access, independent identifiers and no publication. |

## Concrete native defect and repair

The initial native scanner called generic ISBN validation for every remote
field. A valid ISBN-13 in `isbn10` or `isbn_10` therefore looked healthy and
could match a second edition. The reverse mismatch had the same problem.
Diagnostics and candidate matching now share field-aware validation. Correct
ISBN-10 values still canonicalize to ISBN-13, while 979 identifiers remain
ISBN-13 and generic local or remote `isbn` fields accept either valid format.

Invalid checksums, non-text values, invalid UTF-8, NUL and oversized values
remain rejected without throwing on imported data. Missing fields are not
errors. Valid independent fields may still identify a review candidate without
hiding other malformed fields. No peer object, shelf state or identity is
modified, and different readers are never combined.

## Evidence boundary

The checkpoint records a baseline failure against the prior scanner, focused
regressions, existing control results and scoped strict checks. Results are
evidence only after the actual commands finish. This note does not claim a
global security pass, full matrix qualification, deployment, concurrency
experiment or browser soak. Those release gates remain open.

<!-- end of UPSTREAM_MATRIX_BOOKWYRM_ISBN_SLOTS_2026-10-05.md -->
