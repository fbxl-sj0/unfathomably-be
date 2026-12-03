# Current-patch reconciliation: moved refs and block-sync migration

Snapshot: `UPSTREAM_MATRIX_HEADS_2026-10-23T181648Z_CURRENT_PATCH.csv`.

## Separate workstreams

- The 1,412-row historical ledger remains its own reconciliation task. Its
  dispositions do not count as current-head patch reviews.
- The block-synchronization schema migration is adopted into the current-patch
  workstream, not the historical ledger. The source migration and its state,
  cleanup, and test files already exist. This receipt classifies the work; it
  does not claim the migration has been run or qualified on a live database.
- Live migration execution and its guardian/supervisor controls remain owned by
  the separate migration operation. This review did not inspect or change
  those controls.

## Inventory correction

- The behavior matrix has 52 lanes and 52 mapped source repositories.
- The refresh input resolved 53 ref rows: Streams has two tracked branches.
  FediGroups was an unmapped candidate and is not a 53rd source repository.
- All 53 queried ref rows resolved. This is ref-acquisition evidence, not a
  patch-review or completion ratio.
- Earlier `53/54` and `54/54` statements in Batches BT and BU were not valid
  global completion measures. The aggregate reviewed-SHA numerator remains
  unreconciled against the 52 lanes; do not reuse those ratios.

## Refs that advanced

The full old/new refs and comparison inputs are preserved in the snapshot CSV.
These six new heads were screened against their changes since the previous
observed refs:

| Project | New head | Commits in ref comparison | Patch-level disposition |
| --- | --- | ---: | --- |
| Discourse | `c1b8ed595344c4c1c33e090cc7ab0caf1a9d99ba` | 11 | Link-fetch port restriction is already covered for RichMedia redirects; the remaining changes are product-specific or have no equivalent behavior to port in this slice. |
| dokieli | `4c1ff6eadc821bee56d3522d90816f55eefb8104` | 3 | Archive progress and URL-preservation behavior belongs to its browser extension workflow; no direct FE/BE counterpart was found. |
| GoToSocial | `4c6e0a72e1b8d10c0b18fbe2d804656c73c7cfc7` | 1 | Poll option labels remain plain text locally; no HTML-to-label defect was found. |
| Manyfold | `93e78f89667cd9dcd69ba58f958b71e0f69679fe` | 12 | FreeCAD priority and F3D preview changes are renderer/plugin-specific. The hard-coded black preview is not appropriate for our configured theme. |
| Mastodon | `f045f6b43fa813564ddeaeffd8d7736e0ef19835` | 3 | Admin health dashboard overlaps existing operational checks. Added BE regression tests for Unicode-IDN mentions and Cyrillic/Japanese URLs; no runtime algorithm change was justified. |
| NodeBB | `7e51e555d0a4e6ea251196967cfbdd9ff384d4c3` | 2 | This ref movement is version/changelog-only; runtime fixes in earlier NodeBB history are outside this comparison. |

The Discourse Onebox-style port lesson is already applied at the RichMedia
boundary: public-only redirects are followed through Tesla, the allowed-port
middleware checks each destination, and Hackney native redirects are disabled
for public-only requests. This check is intentionally not generalized to
ActivityPub federation fetches.

Mastodon's persistent server-check dashboard is not claimed as equivalent to
our health endpoint. The BE has health checks, a search-backend health worker,
janitors, and rate-limited admin alert DMs; the FE search found only the health
response schema, not an admin dashboard. A dashboard remains a separate UX
opportunity, not a safe reason to add another persistence migration in this
patch batch.

## Qualification and remaining work

- Current-patch work in this batch: six advanced repository refs screened;
  detailed behaviors above were compared with local implementation.
- No aggregate current-head review numerator is asserted until reviewed SHAs
  are joined to the canonical 52-lane inventory.
- Added IDN regression coverage in `test/pleroma/formatter_test.exs`. No BE
  runtime source, FE source, changelog, migration, or production state changed.
- The focused formatter test did not reach ExUnit on Windows. Its first run
  stopped because `uname` was unavailable; after using installed Unix tools
  and a temporary `Y:` mapping for the path with spaces, compilation stopped
  in native dependency `majic` because the Windows C compiler lacks POSIX and
  Erlang headers. This is an environment qualification failure, not evidence
  of an application test failure. The tests remain unqualified.
- The implementation note records prior private focused tests and Pixelfed
  wire-smoke receipts. These do not replace canonical fault-harness
  integration, broader network/SQL interleavings, unknown-source convergence
  acceptance, a safe migration handoff, and rolling-HA delivery. The migration
  has not been enabled in production.
- Next current-patch action: reconcile exact reviewed SHAs to the 52-lane
  inventory and continue with the next unreviewed current upstream refs. Keep
  the historical 1,412-row ledger task separate.
