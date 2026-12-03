# Upstream Matrix Patch Review, 2026-10-23, Batch U

## Iceshrimp.JS

Official project listing: <https://iceshrimp.dev/iceshrimp/iceshrimp>

The official listing identifies current HEAD `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` (`Release: v2026.5.5`, 2026-10-21). It also exposes recent file-tip messages for an SDK build stub, an `emudhra-preload.mjs` path correction, a Bull dashboard admin restriction, and an admin-permission requirement for backend admin endpoints.

Exact diffs could not be retrieved: direct commit pages, `.patch`/`.diff` URLs, and the Forgejo API redirected to a sign-in response during review. Search-indexed metadata is not sufficient to establish affected code, threat boundary, or behavioral details.

Disposition:

- `89e666506e82bdff47d104794476dffd970e984f`, `[backend] Fix emudhra-preload.mjs path`: open; do not conflate the filename with the separate eMudhra root-certificate incident or infer the fix from its title.
- `813af67eb876f2457ad57e32bb83245789d71afb`, `[backend] Restrict bull dashboard to admins`: open; no local security equivalence is claimed until the changed route and authorization contract can be inspected.
- `f279120128f7d58f18de9b887e92db584512d6ce`, `[sdk] Add stub tsup config`: open; likely build tooling, but its actual configuration and compatibility impact were not available to verify.
- The official listing shows a 2026-10-20 admin-endpoint permission change under `locales`, but does not expose its commit SHA or patch in the accessible result. It remains an unreviewed security signal, not a disposition.

No backend or frontend source change was made. Revisit this lane when the official forge exposes public commit diffs or an accessible source mirror is available.
