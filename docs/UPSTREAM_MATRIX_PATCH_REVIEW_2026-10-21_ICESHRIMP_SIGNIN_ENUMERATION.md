# Iceshrimp sign-in enumeration patch review

- Upstream: Iceshrimp commit `cb86316507f2152b5cf1fe98e514830f8836f325`.
- Change reviewed: the sign-in failure response changes from HTTP 404 to 403
  so an unsuccessful attempt does not expose whether the account was found.
- Local comparison: the OAuth password-grant path collapses generic failures
  to `400 Invalid credentials`; the configured authenticator also returns the
  same `:invalid_credentials` result for malformed or failed credentials.
- Disposition: no additional status-code change. The account-enumeration
  signal addressed by this patch is already absent from the local generic
  failure path, and changing OAuth's established error status would not add
  protection.
- Qualification: source-level comparison only; tests were not run in this
  batch.

<!-- end of review -->
