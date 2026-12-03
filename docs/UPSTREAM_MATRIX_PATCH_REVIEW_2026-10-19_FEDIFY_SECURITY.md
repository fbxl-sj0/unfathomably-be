# Fedify security patch review - 2026-10-19

## Upstream evidence

Fedify 2.4.4 was released on 2026-10-12. Its security notes cover:

- GHSA-8863-8468-7hq7: reject an actor document unless its `id` exactly
  matches the requested actor URI. This prevents keys from another actor's
  document, including same-origin documents and redirect targets, being
  attributed to the requested actor. The release also changes the built-in
  persistent key-cache generation so entries checked under the weaker rule are
  fetched again.
- PR #1295: reject document URLs with username/password components, including
  redirect and alternate-document targets, independently of private-address
  policy.

Primary sources: [Fedify 2.4.4 release](https://github.com/fedify-dev/fedify/releases/tag/2.4.4),
[actor-document binding patch](https://github.com/fedify-dev/fedify/commit/b0d79c594a2d1a5548d011f1e5631f791d59bf1a.patch),
[credential-URL patch](https://github.com/fedify-dev/fedify/commit/91c67cf68d133e9fdbe30fb769a83e78bfd6f4f1.patch),
and [key-cache generation patch](https://github.com/fedify-dev/fedify/commit/1cade13e4e7767ad805fb1562da21f39830460ff.patch).

## Unfathomably disposition

- Actor identity binding is already enforced in the HTTP-Signature resolver:
  `test/pleroma/signature_test.exs` has the regression case
  "rejects an actor document served at a different actor ID". Shared-key
  documents additionally require the fetched actor's reference ID to equal
  the requested `actor_id`; the FEP-8b32 proof verifier checks the same exact
  actor ID before accepting its assertion key.
- Credential-bearing URLs are already rejected by
  `Pleroma.HTTP.DocumentBudget.normalize_url/1`. Both initial document starts
  and followed URLs pass through that normalizer. Federation redirects call
  `DocumentBudget.follow/2` before issuing the next request.
- Added integration regression coverage proving a credentialed document URL
  is not requested and a redirect to a credentialed URL does not trigger a
  second HTTP request, in `test/pleroma/http/remote_document_test.exs`.
- No runtime backport, FE change, deployment, or changelog entry is needed for
  these behaviors because the protections already exist. The cache-generation
  change is specific to Fedify's persistent KV cache; no local cache migration
  was inferred from it. This review did not query production data for historic
  poisoned actor rows.

This closes the reviewed Fedify identity-binding and credential-URL findings,
not the complete Fedify commit history or the 52-repository matrix audit.
