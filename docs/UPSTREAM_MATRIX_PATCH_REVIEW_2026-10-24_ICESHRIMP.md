# Iceshrimp.NET current-head review

Review date: 2026-10-24

Repository: [iceshrimp/Iceshrimp.NET](https://codeberg.org/iceshrimp/Iceshrimp.NET)

The previously recorded head `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` is no
longer available in the repository's current commit history. The official API
currently reports `dev` at `24b98730cc438e849e4749c9eac4443c39fd7505`. The four
commits dated 2026-10-21 through 2026-10-23 were reviewed:

- `01cfddb044d4701fd9fc6d0e3201cbd368049096` adds CA certificates to Alpine
  SDK images while the base image lacks them.
- `55c7c98aa77b820e83d63a0333c68bb6543d0627` moves CA installation between
  SDK and runner images as the build/runtime needs changed.
- `6ec06d40161368f358826e81621e5398a87aa09f` adds the package to the final
  Alpine runtime image.
- `24b98730cc438e849e4749c9eac4443c39fd7505` removes the extra package steps
  after the upstream Alpine images include the certificates.

## Disposition

No source change is needed. The BE Dockerfile uses Ubuntu 22.04 and installs
`ca-certificates` in both build and runtime stages; it also enforces the
configured minimum package version. The Alpine-specific add/remove sequence
does not transfer to this image.

Additional relevant commits visible in the current history were checked for
applicability: Iceshrimp's invalid `Content-Encoding: plain` repair has no
matching literal header setter in the BE; its poll eager-loading fix is specific
to its ORM navigation model; the approximate PostgreSQL row estimate is a
different admin-statistics tradeoff; and its S3 key-prefix idempotency change
has no equivalent configured-prefix transformation in our validated S3 key
builder. None justified a BE or FE port.

This receipt covers the four commits in the last-seven-day window and records a
no-port result for this matrix target.
