# Pixelfed redirect-origin follow-up

Upstream commit: `e7c2446`, “Normalize origin host from validated hop for header forwarding”

Source: [Pixelfed commit](https://github.com/pixelfed/pixelfed/commit/e7c2446)

## Disposition

No runtime fix was needed. The corresponding safety property is already present
in Unfathomably's shared HTTP redirect middleware. `Pleroma.HTTP.RedirectCredentials.origin/1`
normalizes scheme, hostname, default port, case, trailing dots, and IDNA host
encoding. The middleware captures that normalized origin and compares each
redirect hop with the same normalization before restoring caller credentials.
Unlike a host-only comparison, it also treats a scheme or port change as a
different origin and strips origin-bound credentials.

The existing `Pleroma.HTTP` regression tests cover case and trailing-dot
normalization, as well as credential removal after host, port, or scheme
changes. This follow-up adds an explicit punycode hostname case so the IDNA
normalization boundary stays covered. It does not change Pixelfed media-fetch
behavior or permit credentials to cross origins.

## Qualification

The new regression case has not been executed in this Windows environment. The
known `majic` native build dependency currently prevents the standard backend
test startup path here. Treat the code as unqualified until the focused HTTP
test is run in the supported POSIX/CI environment.
