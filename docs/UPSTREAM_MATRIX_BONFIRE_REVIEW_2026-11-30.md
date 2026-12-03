# Bonfire current-head review

Review date: 2026-11-30

## Review boundary and accounting

- Upstream: official Bonfire main, through 15f63a53417c21d1a1f4d398a5fc51342ce622d8.
- Saved inventory: 196 commits. Current-head delta: 47 commits. Exact unique coverage: 243 SHAs.
- Review receipt: rebased-fbxl/.codex-deploy/upstream-useful-followup-20261123/Bonfire-review-2026-11-30.tsv.
- The 58 exact-SHA prior dispositions were retained without rereading. The other 185 SHAs received new patch reviews. The receipt has 243 rows and 243 unique SHAs.
- New review categories (185): 49 translations; 49 Mix release/dependency-lock changes; 5 API-coverage measurements; 3 CI-only changes; 3 docs/release-text changes; 76 configuration/runtime/build/test/mixed changes.
- Receipt SHA-256: 608b94a0a6e2c317bf3118950eb00c84f470ed37227b71de29cf88e7dd00f26f.

## Useful adaptation

Bonfire commit 1a06d833fdb2a799f8d542dadea1728dc5267a0c (https://github.com/bonfire-networks/bonfire-app/commit/1a06d833fdb2a799f8d542dadea1728dc5267a0c) caps search offsets at 1,000. Deep offsets make PostgreSQL and Meilisearch scan past results users can reach.

The equivalent was adapted to the canonical BE search handlers. Offsets are normalized to nonnegative integers; requests beyond 1,000 return empty results before querying the database or Meilisearch; those responses do not advertise a next-page link. The API operation descriptions and CHANGELOG.md were updated.

Canonical files and SHA-256:

- CHANGELOG.md: ba1f723ccbc24b3fcf89ea3ba719d01e1f0fec4d88a4c3ab1502326f1fc51039
- lib/pleroma/user.ex: 6b11065609b2b48d03808711c273762ad0f28ded7ef4b24254875f3317c2cb91
- lib/pleroma/web/api_spec/operations/search_operation.ex: ccae4f9f6a1617351120c0a0fa5f25c2d5d1105d063455ea9cb2154709744999
- lib/pleroma/web/mastodon_api/controllers/search_controller.ex: 90bda4609d57d8318d6b0bc1f14e52e51d9ed89f976c5f734676ca71a63e931e

The user.ex line is the already-reviewed Pleroma R266 language cast, included to restore canonical/live parity. It is not a second Bonfire-derived implementation. No FE source change was needed.

Other reviewed Bonfire changes either had existing local equivalents or no applicable code owner. The exact dispositions are in the TSV receipt.

## Live verification

Release: uf-bonfire-search-depth-20261130T1450Z.

The four release paths above matched canonical hashes on social-a and social-b. The release plan SHA-256 matched on both nodes: 9c103513a5b5ff2251008dd9bc7be6e6cf8b40d8ed80c53197d391b7d2eb41d2.

At 2026-11-30 15:31 UTC, direct /readyz responses from both nodes reported ready=true, the expected node ID, two connected nodes, and healthy database, drain, cache-recovery, and replicated-media checks. Both services were active with NRestarts=0.

Read-only direct probes on each node returned HTTP 200 and empty results for /api/v2/search and /api/v1/accounts/search at offset 1001. Neither response included a Link header.

Retained per-node rollback archive SHA-256:

- social-a: f9212d22f5c913ed6fd58d1112a059c995714e7202c4cfd6bad0c8b6e534d172
- social-b: f9b3f30e015d9f542c713162f67ba7b0fed485602e85316779422061b7a15de1

The earlier session record referenced a 1,858-path source manifest, but its local copy was absent during this recovery. This receipt therefore claims direct parity only for the four release files listed above. No migration or tests were run in the recovery pass.

## Matrix checkpoint

Bonfire: 243 total / 243 reviewed / 1 implemented / 0 remaining.

Updated in-scope matrix: 2,207 total / 1,484 reviewed / 102 implemented / 723 remaining. Non-ActivityPub Discourse remains excluded. Pixelfed is next with 255 remaining.