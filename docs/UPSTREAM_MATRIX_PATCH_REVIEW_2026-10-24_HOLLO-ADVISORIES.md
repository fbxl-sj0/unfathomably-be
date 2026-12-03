# Hollo federation-security advisory review

Scope: the CSV-selected Hollo/Fedify security-advisory commits. The separate
current-head receipts remain out of scope.

## Dispositions

- Actor-key ownership: already covered. Signature verification resolves the
  signing key through its actor and rejects an Activity whose claimed actor does
  not match that owner. No parallel Fedify-specific implementation was needed.
- Outbound delivery SSRF: already covered by the canonical BE's public-address
  request policy and protected adapter. Initial destinations and redirects are
  revalidated, and the direct Finch path dials the admitted numeric address.
- Unbounded remote documents: actionable gap. The cumulative document budget
  accounted for response bytes after the adapter returned a buffered body, so
  it did not bound peak memory for a single response.

## Repair

Buffered requests using the federation pool now receive a 16 MiB adapter-level
body cap. A caller's lower `max_body` remains effective, and a higher value
cannot raise the cap. Gun and Hackney enforce their existing adapter limits;
the protected Finch adapter now consumes response chunks under the same limit
and stops when the response exceeds it. Explicit streaming and dedicated media
pools remain unchanged to preserve their existing stream and media workflows.

The adapter returns `:body_too_large` for an over-limit response. Federation
churn classification now treats that deterministic response as terminal, so
the same oversized object is not downloaded repeatedly by automatic retries.

## Qualification scope

The focused socket tests cover Finch responses below and above a caller's
configured cap, and the churn test covers terminal classification. The existing
HTTP/2 fixture is used; no remote server or user-visible activity is involved.


## Qualification follow-up

Elixir parsed all five changed source and test files successfully. The focused Mix tests did not reach ExUnit: the direct Windows attempt lacked uname; using a no-space drive alias resolved that issue, but dependency majic then failed because this host lacks arpa/inet.h. WSL and Docker are unavailable here. No additional toolchain was installed, the test process was stopped, and no live deployment was made.
