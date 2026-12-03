# Friendica core current-head review

- Repository: `friendica/friendica`
- Branch: `develop`
- Compared baseline: `c0333d2a8776dd3287a0487723e15f0c9a12b687`
- Current head: `12a7ab697ebe5f62e0ee6ea972c92a646acf4c2e`
- Scope in this pass: bounded HTTP response handling and public-address classification. This is not a complete review of the large release-branch merge; ActivityPub delivery, quote authorization, media, and other changed paths remain open.

## Disposition

- Friendica's `SizeLimitedStream` checks received bytes before writing and is not dependent on a trustworthy `Content-Length`. Its HTTP client also rejects an announced body that already exceeds the configured limit.
- The local Gun adapter already enforces caller-supplied `max_body`, but `append_body/3` previously concatenated the next chunk before comparing the resulting size. The adapter now checks the combined byte count first, avoiding an additional over-limit binary allocation before returning the existing `:body_too_large` error.
- No global response limit was added: existing call sites intentionally use different limits, and media/streaming responses have different size requirements.
- Friendica's `IpAddress` helper has no identified gap to port. Local outbound requests already use `Pleroma.HTTP.PublicAddress`, which validates all resolved addresses, pins the selected address, supports an exact operator allowlist and onion destinations, and includes broader special-use handling.
- Friendica's inbox allowlist now names `Comment`, `Quotation`, and `Review`. The local generic-object path already accepts those types through `CustomObjectValidator`, which enforces bounded JSON, canonical identifiers, fetch provenance, and actor authority. No type-gate relaxation is needed.
- Friendica's Mobilizon location parsing extracts Place names and structured postal addresses. Local Event/Place validation and event rendering already preserve structured address fields; no port is needed.
- Friendica now timestamps outgoing `Undo` and `Delete` envelopes from the action's edit time rather than the original object's creation time. Local ActivityPub builders already stamp those operations with a fresh event date.
- Friendica's group-list paging adjustment uses a distinct `paging-id` for a union of root posts and replies. Its query shape has not been established in the local timeline implementation, so that candidate remains open rather than being copied speculatively.
- The BookWyrm safeguard represents review, comment, and quotation types with JSON-LD blank-node prefixes such as `_:Review`. Local `CustomObject.short_type/1` strips the prefix and classifies these as status objects, so no type-normalization patch is needed.
- Friendica's FEP-044f quote-request changes verify the quoting actor, requested target, and actual quote relationship. Local `QuoteRequestValidator` already binds those same identities and relationships.
- Friendica's Mastodon conversation refactor groups rows from its `mail` table by parent URI and rebuilds the thread chain. Local conversations use user-owned `Conversation.Participation` records and conversation context; the Friendica table/query change has no direct data-model port.
- Friendica suppresses duplicate notifications for community post/Announce pairs. Local group Announce side effects already detect prior announcements and do not enter the ordinary user-notification branch.
- Friendica's expiry worker protects posts referenced by local quotes. Quote-aware retention in the local remote-post janitor remains an open audit question; this pass did not establish its candidate predicate, so no retention change is claimed.
- The release backmerge contains 473 embedded patches. A subject screen found 105 keyword matches; only the protocol/security-relevant changes listed here received exact patch and local-counterpart review. The remaining merge content is not treated as fully audited.

## Qualification status

- Source change: implemented in `lib/pleroma/http/adapter/gun.ex`.
- Tests, lint, build, and deployment: not run in this audit pass.
- Matrix accounting: the Friendica core branch row remains open until its remaining changed behavior is patch-reviewed. This pass does not increase the 15/54 fully reviewed current-ref count.
