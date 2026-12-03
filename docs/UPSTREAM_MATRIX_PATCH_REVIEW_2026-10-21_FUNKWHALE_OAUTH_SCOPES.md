# Funkwhale OAuth scope review, 2026-10-21

## Reviewed upstream changes

- Current `develop` head: `09016b286c5ef876d1615b403783d4a8f7afa963`, a Persian Weblate translation.
- Latest behavior-changing security commit in the inspected history: `cf59a66a`, `fix(back):Oauth validate scopes` (2026-10-14).
- The security change validates requested application scopes against the registering user's permissions and removes older non-superuser applications carrying elevated instance/report scopes.

## Unfathomably disposition

No additional patch selected. OAuth authorization validates administrative scopes against the active account role, and token creation repeats that check against the locked current user row. This covers the privilege boundary without rejecting anonymous app registration, which is needed for clients that register before the user authorizes them. The destructive cleanup migration is not portable to Unfathomably's application ownership and scope model; existing tokens and admin endpoints have separate authorization checks.

Relevant local implementation: `lib/pleroma/web/o_auth/scopes.ex`, `lib/pleroma/web/o_auth/token.ex`, and `lib/pleroma/web/o_auth/o_auth_controller.ex`. Existing focused coverage is in `test/pleroma/web/o_auth/admin_scope_permissions_test.exs`.

This was a source review, not a test run. No FE change, BE behavior change, or deployment was made for this lane.
