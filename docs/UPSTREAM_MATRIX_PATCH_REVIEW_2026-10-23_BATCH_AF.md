# Upstream Matrix Patch Review 2026-10-23 Batch AF

## Scope

Reconciled Gancio commit `311f583d87bb639c5386712bd5c52d03e1cad5b8`,
"minor on actor key retrieval", against the retained primary API comparison
and current native implementation. The immutable source recovery and local
repair are documented in `UPSTREAM_MATRIX_GANCIO_RECOVERY_2026-10-04.md`.

## Source qualification

The local legacy-key URL repair removes exactly one terminal `/publickey` or
`/main-key` suffix. Earlier actor path components, query data, and the key
fragment remain intact. Against the frozen old helper, five regression cases
failed; after the repair, 74 scoped tests passed, including seven new
regressions and 67 controls. Formatting and warnings-as-errors compilation
passed, and the private database fixture was stopped. The retained test log
SHA256 is
`96A3068BC3C9029DCB34D8BBA61184F8AAA11FAF70292A7328E24B9D4E54549A`.

The later exact HTTP named-key, shared-key, and rotation assessment for this
commit completed at source qualification. Its source-bound cohort passed 557
cases, including 26 new signed-request, import, rotation, and recovery
controls, with no failures or exclusions. That assessment is recorded in
`UPSTREAM_MATRIX_GANCIO_2026-10-02.md`.

The refreshed BE QA capture matches current canonical
`lib/pleroma/signature.ex`, `signature_key_id_normalization_test.exs`,
`signature_test.exs`, and `http_signature_plug_test.exs`. Canonical
`lib/pleroma/keys.ex` changed after that capture only for the separate ML-DSA
multibase size limit. The full suite result is not a release pass: 12,604 of
12,623 tests passed, 19 failed, 107 were excluded, and the runner uses OTP
29.0 while the checkout pins 29.1.1.

The BE `changelog.txt` and `CHANGELOG.md` now record the terminal-suffix
normalization. No production write or deployment occurred.

## Disposition

The exact ledger row is now
`local_key_url_boundary_qualified_exact_key_assessment_complete_release_pending`.
The Native API/UI tally moves from 1,371 dispositioned / 41 open-revalidation
to 1,372 / 40 / 1,412 total. Final BE release qualification and HA deployment
remain pending.
