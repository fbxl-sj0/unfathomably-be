# Mastodon ML-DSA HTTP Message Signature review

## Upstream patch

- Repository: `mastodon/mastodon`
- Commit: `ed6f3be007001e3e9b96e63cd0e8c4cef23752cd`
- Subject: `Add support for verifying ML-DSA-44 HTTP Message Signatures`
- Source: https://github.com/mastodon/mastodon/commit/ed6f3be007001e3e9b96e63cd0e8c4cef23752cd

The patch adds the `ml-dsa-44` case to Mastodon's RFC 9421 public-key decoder,
updates its protocol documentation, and adds a signed-request example. The
upstream request example is currently skipped while the project waits for its
Ubuntu 26.04 test runners.

## Local comparison

The canonical backend already has:

- An `ml-dsa-44` RFC 9421 algorithm branch in
  `Pleroma.HTTP.MessageSignatures`.
- ML-DSA-44 public-key and signature size bounds.
- `Pleroma.Keys` handling for ML-DSA-44 multikey actor material.
- `message_signatures_test.exs` coverage for a valid ML-DSA signature and for
  rejecting a signature whose declared algorithm does not match the key type.

This is RFC 9421 HTTP Message Signature verification, not the separate
`mldsa44-jcs-2024` embedded ActivityPub proof format. The earlier audit note
that treated the RFC 9421 path as absent was stale.

## Disposition and qualification

- Disposition: already covered; no additional BE or FE change is justified by
  this commit.
- Scope closed: this exact Mastodon SHA only. Do not infer that the Mastodon
  seven-day slice or platform head audit is complete.
- Qualification: local source and regression-test presence were confirmed by
  targeted search. The ExUnit suite was not run in this pass, so runtime
  verification remains outstanding.
