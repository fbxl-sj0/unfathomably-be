# Matrix patch review: emSign trust-store incident

## Evidence

- The BE lockfile selects Erlang `certifi` 2.17.0, whose CA bundle contains
  `emSign ECC Root CA - G3`.
- Hackney's default TLS trust path consumes the bundled CA certificates when no
  request-level CA override is supplied.
- The emSign ECC Root CA - G3 DER certificate has SHA-256 fingerprint
  `86:A1:EC:BA:08:9C:4A:8D:3B:BE:27:34:C6:12:BA:34:1D:81:3E:04:3C:F9:E8:A8:62:CD:5C:57:A3:6B:BE:6B`.
- emSign revoked eight issuing intermediates for CA key compromise. Removing
  only the affected root avoids the collateral trust loss from removing every
  emSign root.

## Local disposition

`Pleroma.HTTP.CAStore` filters the exact compromised root from the CA file
selected by the default Hackney path. It caches parsed certificates by path,
size, and modification time. Other roots remain available, and an explicit
request-level `cacerts` or `cacertfile` option remains unchanged.

The regression test compares the filtered PEM file with the Certifi-provided
certificate list and ensures the change removes only the affected fingerprint.
The exact Iceshrimp.js current-head commit crosswalk remains open until its full
patch SHA and complete diff are recorded. This code change is not a claim that
other HTTP transports or custom CA overrides have been audited.

## References

- [Certifi security advisory GHSA-6q48-6c7w-9gw2](https://github.com/advisories/GHSA-6q48-6c7w-9gw2)
- [Mozilla incident discussion](https://groups.google.com/a/mozilla.org/g/dev-security-policy/c/0R3XLJL6FuE)

## Qualification

- Source and regression test added.
- Focused test, strict lint, release build, deployment, and live transport
  verification remain pending.
