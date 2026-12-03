# Pixelfed FEP-044f quote-consent review - 2026-10-24

## Upstream change

Repository: [Pixelfed](https://github.com/pixelfed/pixelfed)
Commit: `97d212685a435562314fc50b4a9faec36026f307`

The commit hardens quote-consent state handling. On deletion of an original
post, approved quote authorizations are marked revoked and their `Delete`
activities are sent while the original post URL still resolves. Revoked rows
are retained when a quote author later deletes their post, so deleting the
quote cannot erase a denial record and permit a fresh request. Repeated
requests for an already-approved quote are answered to the actual requester
instead of being rejected solely because the stored actor differs.

## Protocol implications

FEP-044f is a draft consent mechanism, not just another quote URL alias. The
quoted object may advertise `interactionPolicy.canQuote`, but that policy is
advisory; actual verification uses a dereferenceable `QuoteAuthorization`.
The quoter sends `QuoteRequest` with the quoted object as `object` and the
proposed quote as `instrument`. Approval returns `Accept` with the
authorization in `result`; rejection returns `Reject`. A valid authorization
must bind the quote object, quoted target, and quoted author. Deleting the
authorization revokes consent. Receivers must not display an unapproved quote
as authorized and must preserve the quoted object's visibility and block
constraints.

The protocol deliberately avoids embedding the quote or target object in the
authorization where doing so could disclose private content. A delete of the
original status alone is not a sufficient revocation mechanism: quote authors
who are not followers may not receive that delete, and asynchronous delivery
after soft deletion may no longer be able to construct the authorization URL.

## Local status and disposition

Unfathomably's existing quote interoperability includes legacy `quoteUri` and
Misskey-family `_misskey_quote` handling, but this review does not establish
whether the current source implements FEP-044f request, stamp validation, or
revocation semantics. No runtime source was changed. Treat consent-aware quote
support as an actionable candidate pending a focused local source audit, not
as an implemented feature or a confirmed vulnerability.

Before implementation, trace the complete lifecycle across outbound quote
creation, inbound `QuoteRequest`/`Accept`/`Reject`, stamp dereferencing and
identity validation, object visibility, status deletion, quote-post deletion,
and repeated request handling. Add regression coverage for unauthorized or
cross-actor stamps, private targets, co-hosted actors, duplicate requests,
revocation delivery ordering, and retention of revoked deny records. Do not
emit a bare FEP-044f quote alias as a substitute for consent validation.

## References

- [Pixelfed commit 97d2126](https://github.com/pixelfed/pixelfed/commit/97d212685a435562314fc50b4a9faec36026f307)
- [FEP-044f: Consent-respecting quote posts](https://fediverse.codeberg.page/fep/fep/044f/)
- [Mastodon ActivityPub quote interoperability notes](https://github.com/mastodon/documentation/blob/main/content/en/spec/activitypub.md)

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_PIXELFED_FEP044F_QUOTE_CONSENT.md -->
