# Upstream matrix patch review: 2026-10-22, batch H

## Fedify

Reviewed Fedify's current 2.4.x changes and the related security advisories on
2026-10-22. This was a patch-level applicability review, not a dependency
upgrade.

- GHSA-8863-8468-7hq7: Fedify previously accepted a different actor's document
  while resolving an actor ID. `Pleroma.HTTP.SharedKeyDocument.resolve/3`
  already requires the fetched document's reference ID to equal the requested
  actor ID. Added a regression case for a mismatched fetched actor ID to
  `test/pleroma/signature_document_authority_test.exs`.
- GHSA-4qhx-hhwf-8685: Fedify now rejects signed activities whose ID origin
  differs from the signing actor. The local `Pleroma.Web.Plugs.InboxGuardPlug`
  already rejects this before inbox work is queued. Existing inbox-guard tests
  cover the rejection, so no duplicate implementation was added.
- GHSA-9rfg-v8g9-9367: Fedify's JSON-LD named-graph signature bypass does not
  map to the local verifier. Unfathomably verifies the supported JCS Data
  Integrity Proof suites and does not verify legacy RDF-canonicalized Linked
  Data Signatures. The context-lifetime workload tests also ensure proof
  verification does not fetch remote JSON-LD contexts.
- Fedify PR #1051 preserves a producer's exact signed child JSON when a typed
  object is embedded in a parent. Unfathomably does not produce embedded
  Linked Data signatures, so this producer-side serializer change has no local
  path to port.
- Fedify 2.4.2's malformed-context handling and preloaded FEP context changes
  are not directly portable: local proof verification does not resolve remote
  JSON-LD contexts.

The only change from these findings is the regression test above; no runtime
behavior, dependency, frontend, or deployment change was required.

## Infrastructure note

The operator reported a brief simultaneous outage of Proxmox1 and Proxmox2.
Treat any overlapping social-a/social-b disconnects as infrastructure-
correlated unless they persist after host recovery. This batch did not inspect
server logs or assert the outage's exact duration.

## Upstream references

- Fedify 2.4.x changelog: https://fedify.dev/changelog
- GHSA-8863-8468-7hq7: https://github.com/fedify-dev/fedify/security/advisories/GHSA-8863-8468-7hq7
- GHSA-4qhx-hhwf-8685: https://github.com/fedify-dev/fedify/security/advisories/GHSA-4qhx-hhwf-8685
- GHSA-9rfg-v8g9-9367: https://github.com/fedify-dev/fedify/security/advisories/GHSA-9rfg-v8g9-9367
- Fedify PR #1051: https://github.com/fedify-dev/fedify/pull/1051

## Qualification

The focused `mix test test/pleroma/signature_document_authority_test.exs` did not complete. Native Windows dependency compilation first failed because `uname` was unavailable. WSL is not installed. Adding Git for Windows Unix utilities exposed an `erlang.mk` path-with-spaces parsing defect (`E:\soapbox and rebased\...` was split into make targets); the recursive make process was interrupted before it consumed further resources. The regression test therefore has no pass receipt yet. This is a local build-environment limitation, not a reported assertion failure.
