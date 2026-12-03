# Iceshrimp eMudhra certificate-key mitigation

## Upstream change reviewed

- Project: Iceshrimp (`dev`)
- Commit: `382a546f1a6d905fbe663538d374ea6459ac8fb1`
- Parent: `feee759dc4e8b54c96917a82da654589f490c5cb`
- Current inspected head: `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`
- Changed paths: `packages/backend/emudhra-preload.mjs` and
  `packages/backend/package.json`.
- Upstream behavior: install a process-wide Node TLS preload, inspect each
  certificate's SPKI in the presented chain, and reject any of eight public
  keys revoked after the eMudhra compromise. The start, debug, and test entry
  points all load the preload.

## Unfathomably adaptation

The existing CA-bundle filter removes the emSign ECC Root CA - G3 from the
default Hackney trust set. That is useful defense in depth, but it does not
equate to checking compromised issuer keys throughout the peer-provided chain
or cover the other TLS adapters. The new shared verifier checks the eight
upstream SPKI SHA-256 values on valid certificate events and composes with the
adapter's existing verifier. It forces peer validation while preserving custom
CA files, hostname checks, and verifier state. The guard is applied at the
shared HTTP adapter boundary for Gun, Hackney, and Finch, and to Hackney's
protected request path.

## Qualification status

- The first patch attempt contained invalid Elixir comment syntax and a
  malformed test invocation. Both were corrected before qualification.
- The new verifier module compiled in isolation and its four focused ExUnit
  cases passed with a clean one-pass runner.
- The full Mix test did not reach ExUnit. PowerShell lacked `uname`; running
  through Git Bash exposed the checkout path's spaces to `erlang.mk`, causing
  recursive Make target warnings. That command was stopped after 30 seconds to
  conserve resources. Do not retry from this path without a bounded, space-free
  build path.
- The shared HTTP wiring and adapter integration were not compiled or exercised.
  Strict lint, release build, and runtime transport checks also remain pending.
  This change is not yet fully qualified or deployed.

## Primary references

- Iceshrimp commit `382a546f1a6d905fbe663538d374ea6459ac8fb1`.
- [Erlang/OTP SSL verification callback documentation](https://www.erlang.org/docs/30/apps/ssl/ssl.html).
- [Erlang/OTP public_key certificate API](https://www.erlang.org/docs/28/apps/public_key/public_key.html).

## Current Iceshrimp head review

The current `dev` head is `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`. The exact
range since the previously recorded head `1aac2e5b620e188ee86ed1d090a390f55b06c82c`
contains three commits:

- `89e666506e82bdff47d104794476dffd970e984f` fixes the preload import path in
  the backend start scripts. This is a Node package-path correction and has no
  direct Erlang/Elixir port.
- `f279120128f7d58f18de9b887e92db584512d6ce` adds a `tsup` entry/output
  configuration for the Iceshrimp SDK. Unfathomably does not build this SDK,
  so there is no matching source change.
- `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9` updates the release version and
  changelog only.

The full tree comparison was 3,677 paths to 3,678 paths, with seven changed
paths including directory-tree hashes. The backend package diff confirms that
all three launch scripts now load `./emudhra-preload.mjs`. The security
behavior itself is in the earlier `382a546f1a6d905fbe663538d374ea6459ac8fb1`
commit reviewed above and adapted in the BE patch.
