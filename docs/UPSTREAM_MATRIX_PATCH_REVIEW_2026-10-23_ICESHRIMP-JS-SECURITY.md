# Iceshrimp.JS current-head security review

Review date: 2026-10-23

## Upstream window

- Repository: [Iceshrimp.JS](https://iceshrimp.dev/iceshrimp/iceshrimp)
- Current head: `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`, release v2026.5.5,
  dated 2026-10-21.
- The preceding v2026.5.4 release contains a security-hardening batch dated
  2026-10-20. The [official changelog](https://iceshrimp.dev/iceshrimp/iceshrimp/src/branch/dev/CHANGELOG.md)
  summarizes the release; the [Forgejo commits API](https://iceshrimp.dev/api/v1/repos/iceshrimp/iceshrimp/commits?limit=20&sha=dev)
  identifies the exact head and recent commit subjects. Commit detail pages
  redirect anonymous requests to sign-in, so this is a partial current-head
  disposition, not a claim that every patch in the batch has been closed.

## Local comparisons

- Iceshrimp's image fix adds a 64-megapixel ceiling alongside its per-axis
  limit. Unfathomably already rejects images exceeding a pixel or axis bound
  and has a regression for that behavior in
  `test/pleroma/helpers/image_metadata_test.exs`; no duplicate runtime guard
  was added. Exact numeric threshold parity remains unverified.
- Iceshrimp's administrator-token restriction is covered by Unfathomably's
  separate OAuth admin scopes and tests proving an admin scope does not promote
  an ordinary account to staff.
- The sign-in enumeration change makes invalid-account responses
  indistinguishable at the authentication boundary. Unfathomably's OAuth
  fallback uses a generic invalid-username/password response; its public
  confirmation-resend flow also rate-limits and normalizes the target identity.
- The block-notification fix checks both block directions. Unfathomably's
  notification pipeline already rejects recipients blocked by the actor or
  blocking the actor before persistence and streaming.
- Private-status metadata is already gated by public visibility and
  `visible_for_user?` for an anonymous reader in the static frontend
  controller.
- The Iceshrimp RSS widget, Node.js preload path, and SDK packaging config have
  no direct equivalent in Unfathomably's RSS-source and Elixir release paths.

## Still open in this head window

- Compare the exact changes for Bull/queue-dashboard authorization, additional
  CSP headers, repeated XML escaping, and the nil-safe `requireAdmin` guard.
- Verify moderator-to-moderator password-reset boundaries and map the upstream
  signup-pending/email-verification rate limits to local endpoints.
- Review the 2FA key-removal/authenticator-data changes against the local MFA
  surface before deciding whether they have an equivalent.

No runtime source, changelog, FE, dependency, or deployment changes were made
for this partial review. The full Iceshrimp.JS current-head window remains open.

## Follow-up: confirmation-resend throttle coverage, 2026-10-24

The local public confirmation-resend flow already applies the configured
per-client-IP `account_confirmation_resend` limit. Added a focused regression
case to `test/pleroma/web/auth_completion_rate_limit_test.exs` that expects the
first request to succeed and the next request from the same client to return
429. This adds test coverage only; the runtime throttle was not changed.

The new case was not run in this turn. The remaining Iceshrimp.JS admin-queue,
CSP/XML, password-reset authorization, broader pending-registration, and 2FA
comparisons remain open; this follow-up does not close the current-head review.
