# Legacy Matrix Ledger Resume After Data Row 632

Date: 2026-10-23

Canonical ledger: docs/UPSTREAM_MATRIX_WINDOW_2026-10-01.csv

Scope: the next five deterministic _open data rows after the prior cursor at
row 632. This is the legacy commit ledger only; current-head patch-review work
and the separate Native API/UI owner selector are not merged into this cursor.

## Canonical file lookup reconciliation

The searched spelling lib/pleroma/http/activity_pub_document.ex does not
exist in canonical BE. The canonical module is
lib/pleroma/http/activitypub_document.ex (one word), and it exists. It was
inspected: it performs bounded ActivityPub document discovery using the
DocumentBudget, advertised Link/HTML alternates, and content negotiation.
It does not authenticate inbox deliveries or itself validate an inbound
IntegrityProof. This path correction does not change current-patch source.

## Five row decisions

1. Data row 653, pixelfed/pixelfed@ca1ac0f2dd2eed6c2d73ac40d8506238b4cf8a5f:
   keep the existing block-sync assessment open. The local inbox hook and
   signed, opt-in, same-origin checks are present; migration/runtime
   qualification is still pending. No current-patch source was changed.
2. Data row 715, pixelfed/pixelfed@c32642e686d1f6765bccb650d687d1c2b8a6a5c4:
   no direct place-cache port. Local BE has no equivalent place-membership
   cache owner. Keep the row's broader Native API/UI owner open.
3. Data row 773, pixelfed/pixelfed@a4b4fb3a583c4de5f603fa03092d580336d208c3:
   keep open. This is a 305-file staging merge with multiple unresolved
   behavior areas; this pass does not claim a complete patch decomposition.
4. Data row 811, pixelfed/pixelfed@227174bd626b2d9a766ca03d3b82b539305dfd76:
   no direct port for the legacy Laravel App\Status morph alias; no such
   local schema alias exists. Keep the separate typed-link owner assessment open.
5. Data row 1082, fedify-dev/fedify@e12efd6328281ae40169d25cc63bfa0a41cdd10c:
   no runtime port; the commit improves Bun/Workers test discovery and failure
   semantics. Keep the complete matrix/page-inventory owner open.

The CSV Disposition cells remain unchanged for all five rows. Only their
Evidence cells were appended. No BE/FE source, tests, changelogs,
current-patch receipt, migrations, production systems, or deployment state
were changed.

Starting cursor: data row 632
Ending cursor: data row 1082
Next deterministic open cursor: data row 1344
Rows remaining after this slice: one at or beyond the current open cursor.
