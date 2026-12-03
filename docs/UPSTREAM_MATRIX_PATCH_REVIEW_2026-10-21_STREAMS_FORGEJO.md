# Exact-Head Patch Review: Streams and Forgejo

Review date: 2026-10-21

This receipt covers two exact upstream heads. It does not change the historical
commit ledger, the Native API/UI candidate count, or the overall matrix review
completion count.

## Streams

- Commit: `02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e`.
- The release patch changes ActivityStreams value sanitization and JSON
  encapsulation. The relevant interoperability principle is that ActivityStreams
  `name` values are plain text; HTML escaping belongs at an HTML rendering
  boundary, not in the federated object.
- Canonical BE already applies that principle narrowly when constructing local
  native objects. It retains the plain title in `name`, while HTML-producing
  paths continue to escape values where they enter markup. The broader upstream
  sanitizer change is not copied because it changes imported scalar handling
  beyond the demonstrated local defect.
- Qualification attempt:
  `mix test --no-compile test/pleroma/web/activity_pub/native_object_revision_test.exs`
  did not reach ExUnit. The `:gun` dependency's `erlang.mk` could not detect the
  Windows platform because `uname` is unavailable (`uname -s` / `uname -o`).
- Disposition: the narrow source repair is present; runtime qualification and
  deployment remain open. This is not a test pass.

Primary source:
https://codeberg.org/streams/streams/commit/02e8e88e0a0a73cdff228eb4ebd8aa307e2fa26e

## Forgejo

- Commit: `1004f488c2849555dd5bce7007b32979e36e6043`, dated 2026-10-21.
- Adds an authenticated REST endpoint to reply to a pull-request review thread,
  including validation that the parent comment belongs to that pull request
  and that pending reviews accept replies only from their reviewer.
- Canonical BE contains Forgejo repository discovery, but no Forgejo REST
  client, account authorization flow, or pull-request review-thread workflow.
  The commit is not an ActivityPub federation behavior and cannot be adopted as
  an isolated compatibility fix without first designing that integration.
- Disposition: no patch selected; retain as a future Forgejo product-integration
  candidate, not a federation defect.

Primary source:
https://codeberg.org/forgejo/forgejo/commit/1004f488c2849555dd5bce7007b32979e36e6043

## Follow-up

Qualify the existing Streams native-object title regression in an environment
that can compile the BE dependencies, then continue exact-head reviews from the
matrix's open patch-review queue. No BE/FE source or release version changed in
this review; no deployment was performed.
