# Matrix head review: Lemmy PostgreSQL TLS verification

- Repository: `LemmyNet/lemmy`
- Head reviewed: `c863b1605468662a3aaeae966e57447f9c90c35a`
- Upstream commit: [Use root certs for TLS DB connections, rather than allowing any self-signed](https://github.com/LemmyNet/lemmy/commit/c863b1605468662a3aaeae966e57447f9c90c35a)
- Patch scope: replace a custom accept-any-certificate Rustls verifier with a root-certificate store for `sslmode=require`.

## Unfathomably disposition

The unsafe custom verifier is not present in Unfathomably. The locked Postgrex implementation defaults TLS to `verify_peer`, loads the Erlang/OTP system CA certificates, and supplies SNI from the configured database hostname. That is already the desired certificate-validation behavior whenever Repo TLS is enabled.

No source change selected. Do not force TLS for installations that deliberately connect to a trusted private database network; deployments enabling TLS should retain peer verification and install their private CA when needed. No build, lint, test, or deployment was run for this review.
