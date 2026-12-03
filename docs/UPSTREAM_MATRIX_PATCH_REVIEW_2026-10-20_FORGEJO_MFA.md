# Forgejo MFA recovery behavior review (2026-10-20)

## Upstream change

Reviewed Forgejo commit `a91d1722febd8833bb5e77fae91265a65eba82fb` from the
official `forgejo/forgejo` repository. It changes a request to `/user/two_factor`
without the temporary 2FA session from an internal-server error to a redirect
back to login, and adds a regression test for that state.

## Local comparison and disposition

Unfathomably has a separate OAuth MFA challenge flow rather than Forgejo's
session-backed `/user/two_factor` route. Its `GET /oauth/mfa` action previously
matched only requests containing `mfa_token`; a direct or expired challenge URL
could therefore miss every controller clause. Added a narrow missing-token
response of `400 Bad Request` and a regression test. Requests with a challenge
token continue through the existing validation and MFA flow unchanged.

The remaining inspected Forgejo commits in this head window concern macOS Unix
listener setup, Forgejo's frontend toast-module TypeScript migration, and
Forgejo-specific mirror handling. They do not map to Unfathomably's runtime or
user workflows and were not ported.

## Qualification state

Focused test added but not run in this batch. The change is in canonical BE
only; the working tree, FE, and live nodes were not synchronized or deployed.

## Scope correction

Only 91d1722febd8833bb5e77fae91265a65eba82fb had its complete diff reviewed in this batch. The macOS listener, toast TypeScript migration, and mirror commits were screened by subject and changed-file metadata only. Their prior non-port statement is preliminary, not a final patch disposition; keep those commits open for patch-level review.
