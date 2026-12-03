# Lemmy OAuth-diagnostics native comparison

Lemmy `87233c6fc5b58ca41453b9e4b1fee69f865c1a3f`, September 24, 2026,
separates identity-claim, token transport/status/JSON and user-info failures.
Its complete two-file official diff is retained with the checkpoint; recovering
the previously missing artifact does not count the commit as reviewed twice.
[Official commit](https://github.com/LemmyNet/lemmy/commit/87233c6fc5b58ca41453b9e4b1fee69f865c1a3f).

Native third-party login already has finite, secret-safe registration failures
and a missing-UID diagnostic. Existing controller regressions prove provider
tokens and connection credentials are not logged. That implementation is kept,
not replaced with duplicate generic warnings or a newly invented OIDC provider.

The analogous gap in Bluesky OAuth is addressed by finite failure stages and
reason codes around metadata, PAR, callback, exchange and refresh boundaries.
Only bounded numeric HTTP statuses are retained from foreign responses. Opaque
transport errors cannot carry credentials into logs or queued errors. Browser
failure redirects remain generic, preserving the existing information boundary.

Response review exposed additional concrete defects: coercing map-valued
`token_type` could raise; token fields were not validated against encrypted-store
bounds; callback get/delete could raise on a racing replay; and PAR expiry values
under sixty seconds were extended locally. Token validation is now pure and
typed, callback state is claimed atomically without a long HTTP transaction, and
positive remote expiries are respected within the local maximum. Original DID,
issuer, scope, PKCE and DPoP protections remain enforced.

Focused evidence must include a red public-refresh baseline, malformed/valid
claim contracts, safe diagnostics, protected callback state and independent
connection replay testing. Test results are claims only after their commands
finish. This comparison does not substitute for consolidated security/dependency
qualification, the actual-wire matrix, HA deployment or every-page browser soak.

<!-- end of UPSTREAM_MATRIX_LEMMY_OAUTH_DIAGNOSTICS_2026-10-05.md -->
