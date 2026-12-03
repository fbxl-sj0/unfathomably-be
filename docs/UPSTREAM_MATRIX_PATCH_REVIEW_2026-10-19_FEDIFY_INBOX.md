# Fedify Inbox Patch Review, 2026-10-19

## Reviewed change

- [Separate inbox authentication from the declared actor](https://github.com/fedify-dev/fedify/commit/e9d72cf728e4d2bcfc0664ced3f01733467a5ac9)

This is a broad framework change covering authenticated principals,
actorless FEP-7aa9 FeatureRequest processing, JSON-LD interpretation snapshots,
queue retry semantics, feature-collection verification, and oversized queue
messages. The relevant behavior was compared with the BE's ActivityPub inbox,
FeatureRequest, signature, and receiver-worker paths; the framework-specific
queue implementation was not copied wholesale.

## Disposition

- **Actorless FeatureRequest:** Already implemented. The inbox guard derives
  the requester only from a verified direct signer and restricts the request
  identifier to that signer's origin. Existing guard and controller tests cover
  cross-origin rejection and rejection when the signer does not own the target
  collection. This is a narrow, operation-specific authorization path, not a
  general exemption for missing ActivityPub actors.
- **Authentication separate from declared actor:** The same security principle
  is applied to FeatureRequest through the verified signer. Fedify's general
  principal-evidence API is framework-specific; no need was found to replace
  Unfathomably's existing HTTP-signature and Data Integrity Proof pipeline.
- **JSON-LD context snapshot in the queue:** Not directly applicable as
  described. This BE queues the original request data and headers, then runs
  incoming verification and activity processing in its receiver worker; it
  does not enqueue a pre-expanded, already-authenticated document that is later
  reinterpreted by a different worker. A broader audit of remote-context reads
  within the proof verifier remains a separate task; this review does not claim
  that every JSON-LD context mutation scenario has been ruled out.
- **Queue idempotency and message-size fallback:** Fedify's queue interface
  and its backend-specific size limits do not map directly to Oban/PostgreSQL.
  Existing local duplicate-delivery and inbound size controls remain the
  relevant safeguards; no matching defect was demonstrated by this patch.
- **Feature collection verification:** The actorless request path already
  requires signer/collection-owner agreement. No source change was selected
  without a reproduced case showing that embedded or redirected collection
  data bypasses that authorization.

## Other reviewed Fedify WebFinger changes

- [Distinguish CLI WebFinger failure reasons](https://github.com/fedify-dev/fedify/commit/cbc8425f1add8908754e19f3e6bcbcb62881dffa) improves Fedify's own CLI diagnostics. There is no equivalent local command workflow to port directly.
- [Document that diagnostic lookups may still reject](https://github.com/fedify-dev/fedify/commit/564e945f844690b57708628170116383f67de450) and [test portable lookup's error result](https://github.com/fedify-dev/fedify/commit/620c09284b4861f411fdd6b7b706cb45fae913c7) apply to Fedify's new diagnostics API and CLI, not to the BE's WebFinger response parser.

## Qualification

No runtime source change was made from this review. Regression coverage for
non-object JSON WebFinger responses was added separately and remains pending on
the supported Linux test runner because the Windows checkout cannot build the
`:gun` dependency that invokes `uname`.
