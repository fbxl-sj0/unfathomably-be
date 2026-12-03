# Upstream matrix patch review - Batch BI

Date: 2026-10-23
Project: Discourse
Commit: `99cca912ac6f9045c39f2729d4c7239c2282f965`
Subject: `SECURITY: Reject disallowed ports in onebox fetches`

## Finding

Discourse validates the final onebox destination after redirects. That closes
the gap where a public or allowlisted hostname redirects to an unintended
service port. Unfathomably already checks public addresses and redirect
targets, but did not restrict RichMedia destination ports.

## Local change

- Added `Pleroma.Tesla.Middleware.AllowedPorts` to RichMedia only.
- Permit HTTP/HTTPS defaults (80 and 443) and operator-configured additional
  ports through `:rich_media, :additional_allowed_ports`.
- Run the check for both streaming and non-streaming requests. The existing
  Tesla timeout middleware remains off the streaming path.
- Added real-wire redirect cases to reject an unconfigured port and accept an
  explicitly configured port for each supported HTTP adapter.

## Disposition

Applicable security improvement implemented. Focused qualification is pending;
the test suite did not reach test execution. `mix format --check-formatted`
passed for the middleware, RichMedia helper, and redirect wire test. The test
command was blocked while compiling the existing `majic` dependency because
the Windows C toolchain lacks `arpa/inet.h`; WSL is not installed. Other
projects and commits in the current matrix remain open and are not counted as
reviewed by this receipt.

## Additional Discourse security commit

- Reviewed `6f7a16d338d2e16f8347aad12d5f6bbc0b5fa368`, which fixed an Ember
  allowlist predicate invocation so only one staff-log context is trusted as
  HTML; self-deletion-supplied context remains text.
- The FE edit-history UI also uses an HTML sink, but its data reaches that sink
  only after `normalizeStatusEdit` applies compatibility stripping and
  DOMPurify. No runtime sanitization gap was found. Added a focused normalizer
  regression test for historical content with script, event-handler, and
  javascript-URL payloads.
- This closes the one FE test-coverage gap; it does not claim that all FE HTML
  sinks or all Discourse commits have been audited.
