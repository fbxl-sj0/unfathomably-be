# Legacy upstream matrix review slice

Date: 2026-10-23

Scope: patch-level review and disposition update for five assigned historical ledger rows. Only the canonical CSV dispositions and this receipt were changed. No product source, changelog, current-head receipt, shared continuity/workstream file, or production system was changed.

| CSV row | Project and commit | Patch evidence and disposition |
|---:|---|---|
| 985 | snac2 de7ca50ba5dc33b1c6d4328d44e59a2eb13adc65 | The patch adds a server option that sets libcurl's process-global force-IPv6 behavior. Rejected as a general federation improvement because forcing IPv6 globally can make IPv4-only peers unreachable and is an operator-specific transport override. |
| 987 | snac2 ff95618e05360d9b85998ac5d7dcf83750e6c578 | The patch adds process-global libcurl switches for HTTP/1.1 and IPv6. Rejected as a direct port: forcing HTTP/1.1 can suppress negotiated HTTP/2, and no peer-specific requirement justifies a global override. |
| 1014 | WordPress ActivityPub 91f058480f7342d4c2094c4a85033ec3e58df89c | The patch updates the @wordpress/scripts development toolchain and lockfile, including a development-only linkifier dependency. Rejected as a product change because it does not alter runtime federation behavior. |
| 1172 | Fedify 5bff017bef40c71c22ba01c208720e13027a1ff9 | The reviewed bundle includes a security fix limiting alternate-document/redirect traversal to 20 hops and detecting loops. This behavior is already covered locally by lib/pleroma/http/activitypub_document.ex, which delegates traversal to Pleroma.HTTP.DocumentBudget: 20-hop bound, normalized visited-URL tracking, request/body limits, and caller deadline/cancellation. Existing tests cover mixed transitions, loops, private alternates, and deadline/cancellation. Closed as already covered, not a new port; this disposition is for the matching traversal finding, not a claim that every unrelated change in the bundled release was ported. |
| 1344 | Ghost ActivityPub 40c2cfb5d43f53608b7a8678cf86d368acb6651a | The patch changes only pnpm-lock.yaml transitive dependency resolutions. Deferred: the lockfile delta needs package-owner and advisory mapping before it can be judged as a security or runtime improvement; no source change is justified by the patch alone. |

## Slice accounting

- Rows reviewed in this receipt: 5.
- Open dispositions before: 23 of 1,412.
- Open dispositions closed: 4.
- Open dispositions remaining: 19 of 1,412.
- Highest reviewed CSV data row (cursor): 1,344.
- The Ghost row remains open as deferred pending dependency-owner/advisory mapping.