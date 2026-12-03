# Legacy Matrix Ledger: First Five Open Rows

Date: 2026-10-23

Scope: the first five rows in deterministic CSV order whose `Disposition` ends in `_open` in `UPSTREAM_MATRIX_WINDOW_2026-10-01.csv`. This is the historical ledger only. It is not a current-head patch review.

The ledger contains 1,412 rows and 1,412 unique `(Repository, SHA)` identities. The suffix-based open set contains 23 rows. The older 206 figure is an overlapping view and is not added to this count.

## Exact row review

1. `les/gancio@900b727bbb04761a9bec8895173b8679dc982d2a` — Gancio, “cleaning keys management” (`local_exact_key_and_proof_assessment_open`). The exact Gancio review at `UPSTREAM_MATRIX_GANCIO_2026-10-02.md` names this SHA and says general separate-key-document resolution and proof-only inbox admission remain open. Preserve `_open`.
2. `les/gancio@28181f0c8198848262158e405a87d9ff37de2fa7` — Gancio, “verify inbound Object Integrity Proof” (`local_integrity_proof_transport_assessment_open`). The same exact review names this SHA and leaves general separate-key-document resolution and proof-only inbox admission open; it does not claim full RSA integrity-proof qualification. Preserve `_open`.
3. `manyfold3d/manyfold@007102543e2a295d9fa4306ad3f5d5d1c5d714ad` — Manyfold, “Bump three from 0.186.0 to 0.186.1” (`shared_three_pair_updated_qualification_open`). The ledger retains the primary-diff SHA-256 and native review evidence. That evidence says the source/artifact parity and native viewer qualification remain unresolved. Preserve `_open`.
4. `mastodon/mastodon@0af05603bbdef4ed2f50ac1da3bf05bd007c8b7a` — Mastodon, “Lock file maintenance (#40723)” (`shared_dom_transport_dependency_contract_stage4_open`). The ledger records the exact primary-diff SHA-256 and local shared-package deltas still requiring owner-range and compatibility assessment. No completed qualification supports closure. Preserve `_open`.
5. `mastodon/mastodon@cac892c707ce0fdae3242d4b0bdbe3fdd6a92e1d` — Mastodon, “Update eslint (non-major) (#40610)” (`eslint_nonoverlapping_peer_contract_stage4_open`). The ledger records the exact primary-diff SHA-256 and remaining compatible package candidates plus unresolved ESLint/plugin peer contracts. No completed qualification supports closure. Preserve `_open`.

## Disposition

No CSV row changed. The exact existing evidence supports retaining, not closing, each of the five rows. The historical ledger therefore remains at 23 `_open`-suffix rows. No current-head receipts, product source, changelogs, frontend, production systems, migrations, tests, builds, or deployments were touched.