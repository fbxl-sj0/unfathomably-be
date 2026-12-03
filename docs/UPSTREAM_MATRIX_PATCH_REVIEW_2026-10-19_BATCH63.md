# Matrix Patch Review Batch 63: Unicode WebFinger Host Canonicalization

## Finding

WordPress ActivityPub commit `1092ffbf5538d8aa3ac76a7dcadc1b406ad08b76`
hardens Unicode WebFinger identifiers across account parsing, IDNA host
canonicalization, and request construction. The directly transferable defect
was in Unfathomably's remote WebFinger resolver: it could retain a U-label in
the HTTP authority and in the `acct:` resource, leaving URL, DNS, and subject
comparison boundaries inconsistent.

## Change

The shared resolver now encodes the host with the locked `idna` library's
IDNA2008 default behavior, lowercases the resulting A-label, preserves a
validated port, and leaves already-ASCII IPv6 authorities intact. It uses that
same authority in both the request URL and `acct:` resource. Encoding failure
returns `:webfinger_invalid_domain`; it never falls back to the raw Unicode
host. The existing username URI encoding remains in place.

Regression coverage checks a Unicode hostname becomes the expected A-label in
the outbound request and resource, and rejects a disallowed Unicode label
before any HTTP request. The focused tests were added but were not run in this
review batch.

## Sources

- [WordPress ActivityPub commit](https://github.com/Automattic/wordpress-activitypub/commit/1092ffbf5538d8aa3ac76a7dcadc1b406ad08b76)
- [RFC 7565, section 6](https://www.rfc-editor.org/rfc/rfc7565.html), which requires IDN labels in `acct:` URIs to use A-labels.
- [Erlang IDNA 7.1 documentation](https://idna.hexdocs.pm/idna.html), documenting IDNA encoding and the default behavior without UTS #46 mapping.
