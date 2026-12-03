<!--
    Project: Unfathomably native peer audit
    File: UPSTREAM_MATRIX_NATIVE_ADMIN_CONFIG_WORKFLOWS_2026-10-07.md
    Purpose: Record the admin workflow follow-up to native capability freshness.
    Responsibilities: Explain source changes, scoped evidence and retained gates.
    Does not claim production deployment or full browser/HA qualification.
-->

# Native admin configuration workflows

This follows the native-142 runtime capability/configuration comparison. It is
not a new peer commit review and does not close its outstanding HA, restart or
MIME/limit correspondence requirements.

## Source repairs

- Configuration reads and saves previously swallowed errors, so callers could
  show success, close an editor or continue a policy write after a failed read.
  They now reject transport, HTTP and invalid-response failures.
- The backend config controller requires `admin:read` for reads and `admin:write`
  for saves. The frontend checks those scopes and captures the account, actor
  URL, credential and client before dispatching request notifications.
- Delayed private responses and failures cannot publish into a changed session.
  They reject as cancellations, which do not generate alerts in the new session.
- A genuinely acknowledged save still invalidates public instance metadata for
  its accepting backend. This is independent of private response ownership.
- Federation policy composition uses the acknowledged read response and checks
  its original owner again before writing. It no longer reads whichever private
  configuration happens to be in the shared Redux store at callback time.
- All five settings workflows provide failed-save feedback and release pending
  controls for retry. Cleanup settings cannot save defaults before a successful
  current-config read. Federation editing closes only after an acknowledged save.
- Configuration failure alerts are owned by the caller rather than duplicated
  by global middleware. Network and response-validation failures are visible;
  they are not discarded merely because they lack an HTTP response.

## Scoped qualification

The required scope has 79 cases: 37 configuration/ownership/policy cases, seven
failure-feedback cases, 17 real page callback/state cases, three metadata-save
cases and 15 existing metadata-hook cases. The UI callback cases use transparent
form shells and isolated requests, not a real browser or production account.
The 61 new cases are separate from the 18 retained metadata regressions.

The first run passed all 79 tests but strict lint rejected four event handlers
that did not return their final promise chains. The failure evidence is retained.
The correction returns those chains; the child qualification records the final
test and zero-warning lint outcomes. No lint rule or console reporter is disabled.

## Remaining release work

Consolidated types, tests, strict lint/builds, dependency/vendor/security review,
protocol and concurrency gates, cross-node configuration freshness, migrations,
B-before-A deployment and every accessible page's ten-minute browser/backend soak
remain required. This batch changes no backend runtime and performs no production
posts, follows, reactions, messages, accounts or token creation.

Existing local dependencies are reused. This batch creates no source, dependency,
build or database copy and no full backup. The existing stopped private backend
QA foundation remains available for the subsequent consolidated qualification.

<!-- end of UPSTREAM_MATRIX_NATIVE_ADMIN_CONFIG_WORKFLOWS_2026-10-07.md -->
