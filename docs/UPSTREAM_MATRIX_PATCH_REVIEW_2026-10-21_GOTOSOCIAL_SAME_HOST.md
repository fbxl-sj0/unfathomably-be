# GoToSocial Cross-Host Dereference Review

Reviewed GoToSocial `main` head
`311cecaeb6e302509c847d20e21185a7ec41d28d` from the official Codeberg
commit diff. It requires status/account IDs, canonical URLs, authorship fields,
and the dereference response to share one normalized host.

Unfathomably already enforces Create actor/object-origin agreement and
remote-fetch response, identifier, and actor-origin containment. Existing
fetcher coverage rejects mismatched `attributedTo`, transport-upgrade origin
changes, redirects that impersonate the requested host, and third-origin
objects. It also accepts a migrated permalink when the original host actually
redirects to the new canonical object.

The GoToSocial rule is therefore not copied wholesale: requiring the initial
permalink host to equal every canonical URI would reject that intentional,
tested redirect migration and can break legitimate split-domain publishing.
The local boundary continues to require evidence of the redirect before
accepting a canonical-host change.

The exact comparison did reveal a narrower interoperability gap. Our origin
comparator lowercased DNS host text but did not normalize Unicode IDN labels to
their punycode form. It now canonicalizes DNS hosts with OTP's IDNA encoder and
normalizes IP literals separately, while still requiring the same scheme and
effective port. Regression cases cover a Unicode/punycode host pair and reject
malformed `xn--` labels. This preserves the tested redirect migration behavior
without adopting GoToSocial's broader same-host rule for every advertised URL.

## Qualification follow-up

The first focused Mix test attempt could not reach assertions: the Windows
build stopped while compiling `majic` because `arpa/inet.h` is unavailable.
Midcom was also unreachable over SSH, so no remote test command ran. A
dependency-free smoke compiled the production containment module in memory and
passed six checks for Unicode/punycode equality, malformed labels, scheme and
port separation, default ports, and equivalent IPv6 spellings. The ExUnit test
file itself remains unqualified; do not report the full test as passing.
