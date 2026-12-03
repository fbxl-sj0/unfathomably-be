# Pixelfed secure-fetch origin normalization follow-up

Review date: 2026-10-24

## Upstream change

Pixelfed PR [#7525](https://github.com/pixelfed/pixelfed/pull/7525), included
in [PR #7451](https://github.com/pixelfed/pixelfed/pull/7451), changes secure
media fetches to establish the credential-forwarding host from the first
validated URL hop. It applies the same host normalization to the initial and
redirect hops, including case, trailing-dot, and IDN punycode normalization.
The regression tests verify that a same-host trailing-dot or case variant
retains caller credentials, while a cross-host redirect strips them.

This is both an interoperability and credential-boundary concern: a
normalization mismatch can strip credentials on a legitimate same-host fetch,
while redirecting credentials to a different host would be unsafe.

## Unfathomably disposition

Disposition: `verification_required`. Compare the local secure fetch and
redirect path's origin comparison with the exact URL normalization performed
before each request. Test case, trailing-dot, and IDN-equivalent hosts, plus
cross-host redirects. Also verify scheme and port behavior explicitly: HTTP
origin includes scheme, host, and effective port, so a host-only comparison
must not accidentally authorize credentials across a different origin.
Preserve the existing public-address/SSRF checks and never relax them to make a
normalization test pass. No local defect or fix is claimed in this receipt.

The current-head CSV was not modified. No source files, changelogs, builds,
tests, or deployments were changed by this review.
