# Postmarks current-head review - 2026-10-24

Source: [ckolderup/postmarks](https://github.com/ckolderup/postmarks). The latest behavior commit in the saved snapshot window is `b32b845c3977d9bdb4091e59df7a38986d94be04`, which hardens the login `sendTo` return path; the repository head is `3437b8ee99cccd5f508f444d454540272efb368d` from 2026-05-15 and only fixes linting.

## Finding

The `sendTo` fix rejects values that are not root-relative paths, protocol-relative `//` paths, browser-special `/\\` paths, and encoded variants after decoding. The earlier check only tested the raw string prefix and could redirect a user to another origin after decoding.

## Local comparison

No equivalent login `sendTo` parameter was found in the reviewed local authentication/OAuth controllers. OAuth callback URIs are checked against the registered application before authorization, and the authorization code exchange requires the supplied redirect URI to match the URI recorded on the authorization. The Postmarks path-only helper is not a replacement for registered OAuth callback semantics.

## Disposition

The issue is a useful security pattern but no matching vulnerable local path was established, so no speculative generic redirect rewrite was made. This supplemental review is not included in the provisional 40/53 count until its exact selected-CSV row join is reconciled.

No source, changelog, test, build, deployment, or CSV disposition was changed.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-24_POSTMARKS_CURRENT_HEAD.md -->