# Matrix audit: quote lifecycle and verified identity

## Scope and evidence

This is a targeted patch review, not completion of the full 53-source matrix.
The frozen enumeration window is after `2026-09-22T13:59:07Z` and before
`2026-10-01T00:00:00Z`. Official GitHub pagination returned 37 WordPress
ActivityPub commits and 289 Fedify commits. Those counts describe enumerated
history, not the number of patches reviewed or fixes required.

## Dispositions

- [WordPress d41c855](https://github.com/Automattic/wordpress-activitypub/commit/d41c85520bc7066e220c3a51bf77bb4236bd4f84): removing a quote must retire its handshake. Already covered by `QuoteAuthorization.reconcile_withdrawn_quote/2`, its existing withdrawal regression, and immutable quote-target validation. No duplicate source change. Unfathomably requires a new post for a different quote target.
- [Fedify 93ecc6d](https://github.com/fedify-dev/fedify/commit/93ecc6d9ac9e0f448bb49613fe1892f1480d00a3) and [87d4b6a](https://github.com/fedify-dev/fedify/commit/87d4b6a11130c92eff9d8c9951926556314cebe0): accept JSON-LD IRI-valued quote references. Existing `@id`, `@value`, and `id` normalization retained; explicit regression coverage added.
- [Fedify 64d391e](https://github.com/fedify-dev/fedify/commit/64d391e869cf60d5a171540e9575a13d6b2d07d6): malformed optional quote references must not reject the surrounding post. Implemented for plain references, legacy aliases and quote Link tags, with a URI size bound and parser-error handling. Explicit null withdrawal remains distinct from malformed metadata.
- [Fedify b479646](https://github.com/fedify-dev/fedify/commit/b479646279fc2cf75c3660b6a5959a69cc58fd41): reuse request-scoped verified identity rather than rediscovering it between verification and owner checks. A real RSA-signature regression reproduced authentication as the wrong user when an acct key's WebFinger response changed after verification. Key lookup and cryptographic verification now share one resolved actor; the verifier returns that actor to the HTTP plug and identity mapper. Payload actors must still match, and expired legacy requests still fail before discovery. Unverified claims and request parameters cannot supply the evidence.
- [Fedify ae1f525](https://github.com/fedify-dev/fedify/commit/ae1f525f2c85a01eb4f85deb9695f4484a42e35d): distinguish raw proof declarations from authenticated evidence. Retained the existing trust boundary: identity statements do not authorize portable actors or arbitrary migrations, and legacy forwarding markers require canonical-origin authentication.
- [Fedify 87ce346](https://github.com/fedify-dev/fedify/commit/87ce346545628c22b235781a4774f7a03e784377): detach only the outer Linked Data Signature when verifying portable compound proofs. No direct port: Unfathomably does not implement that compound proof verifier. Full FEP-ef61 portable actor/gateway support is not claimed by this batch.

## Qualification

- The final combined authentication, signature, forwarding, quote-validation,
  and quote-lifecycle run passed all 159 tests across 11 suites, with no skips.
- Compilation passed with warnings treated as errors; all seven changed
  source/test files passed the formatting gate.
- Canonical strict Credo checks over the affected files found 28 baseline
  findings and 27 current findings, with zero new findings. Comparison keeps
  issue multiplicity but normalizes shifted source locations in duplicate-code
  diagnostics. This is not a claim of warning-free full-repository lint.
- Real RSA-signature regressions cover changing WebFinger answers, caller
  identity-assign injection, and rejection of expired requests before discovery.
- The rolling deployment uses one immutable artifact and scoped rollback
  snapshots. Node readiness and public HTML pages are checked independently.

No frontend source change is necessary for these wire-level and authentication
repairs. Live deployment evidence is maintained in the continuity ledger.

<!-- end of UPSTREAM_MATRIX_QUOTE_IDENTITY_2026-10-01.md -->
