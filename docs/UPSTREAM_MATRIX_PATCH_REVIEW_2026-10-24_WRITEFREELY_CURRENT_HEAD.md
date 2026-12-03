# WriteFreely current-head patch review

Review date: 2026-10-24

## Snapshot candidate

- Repository: writefreely/writefreely
- Branch queried: develop
- Snapshot cutoff: 2026-10-23T18:36:04Z
- Head at or before cutoff: 5d1bc057e86aafb6888bf301376b46ea5e0620e7
- Subject: Prevent IPv6 transition-address bypass in federation guards
- Upstream patch: [WriteFreely commit 5d1bc057](https://github.com/writefreely/writefreely/commit/5d1bc057e86aafb6888bf301376b46ea5e0620e7)

The patch checks IPv4 addresses embedded in IPv6 transition forms, including
6to4, Teredo, NAT64, and deprecated IPv4-compatible addresses. It also
validates the destination at dial time and bounds redirects to five.

## Local comparison

Pleroma.HTTP.PublicAddress has stricter equivalent coverage:

- The full 6to4 and Teredo ranges are denied rather than relying only on their
  embedded IPv4 payload.
- IPv4-mapped and IPv4-translated addresses inherit the IPv4 special-range
  policy.
- The RFC 6052 well-known NAT64 prefix validates the embedded IPv4 address;
  the operator-local RFC 8215 prefix is denied.
- Deprecated IPv4-compatible IPv6 addresses are denied.
- Every DNS answer is checked before selecting an address, and the validated
  address is pinned by the HTTP connection path. The public-address middleware
  runs again for redirect targets.
- Federation redirect handling defaults to five redirects.

Existing Pleroma.HTTP.PublicAddressTest cases cover mapped/translated,
compatible, NAT64, 6to4, Teredo, and native public IPv6 addresses. No additional
source change or test was justified by this commit.

## Disposition

already-covered-more-restrictively-no-port

The upstream SHA was resolved from the official develop commit history at the
snapshot cutoff. The saved CSV was intentionally not reopened; therefore this
review is recorded as a snapshot-time candidate and is excluded from the
provisional unique-row tally until its repository/branch/SHA join is reconciled
against the CSV. No runtime source, product changelog, FE, or live service was
changed. No tests or builds were run in this review.
