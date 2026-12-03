# Postmarks latest-head review: login return redirects

## Upstream range

- Repository: [`ckolderup/postmarks`](https://github.com/ckolderup/postmarks)
- Current head: `3437b8ee99cccd5f508f444d454540272efb368d` (`fix linting`)
- Direct parent: `1704d0bbd61f6734bf1b6d317483db76424ee33e`
- Security commit merged in the range: `b32b845c3977d9bdb4091e59df7a38986d94be04`

## Findings

The security commit validates the post-login `sendTo` path before writing a
`Location` header. It rejects non-path values, protocol-relative `//` paths,
backslash variants, and those variants after percent-decoding. The current head
then changes property access to destructuring and reformats the guard; that
latest commit does not change its behavior. The intervening merge only carries
the guard into the default branch.

## Local disposition

No additional source change is indicated by this range. The FE search found no
login `sendTo`/return-path flow. The BE OAuth authorization controller checks
registered redirect URIs with `App.redirect_uri_allowed?/2` and
`App.safe_redirect_uri?/1` before authorization-code and direct-token redirects,
then falls back to a safe registered URI or `/`. That is the relevant
credential-bearing redirect boundary here; the Postmarks path guard is already
covered by our stricter OAuth allowlist rather than copied as a second rule.

No test, build, or deployment was needed for this no-port disposition.
