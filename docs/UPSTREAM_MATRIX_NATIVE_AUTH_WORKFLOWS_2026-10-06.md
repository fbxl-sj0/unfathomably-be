# Native authentication workflow comparison

## Scope and source evidence

This checkpoint continues retained native workflow comparisons. It is not a
completed matrix review or a deployed release.

- Discourse `028d988548c467305acd5d397f5012a799cc6a22` sends inactive signups
  to account confirmation instead of applying an active-account destination.
- Forgejo `43d185d07796d50127e49be6586a6e40ea176ac1` immediately starts its
  only active provider only when internal sign-in is explicitly disabled.
- Native `registration-form.tsx` already branches on backend confirmation and
  approval policy before credential verification and home navigation. The
  complete inactive-account response/submission comparison remains open.
- Native backend `o_auth_controller.ex` expects a nested `authorization` map.
  It carries the original client state through its provider callback. Dotted
  frontend query keys did not satisfy this contract; bracketed keys do.

## Implemented repairs

The frontend now returns the whole discovery and application-registration
promise chain. A failed registration reaches its caller rather than leaving an
unhandled request behind an apparently successful discovery.

Remote and provider authorization use the exact callback registered by the
frontend, a cryptographically random state, and a ten-minute per-tab session.
Callbacks validate and consume state before token requests. Missing, mismatched,
malformed, expired and replayed state fail closed. A foreign callback does not
consume the legitimate pending request. Stored input is bounded, and diagnostic
messages do not contain client secrets or authorization codes.

New requests no longer write the legacy shared localStorage credential keys;
callbacks do not accept those keys as authority. This checkpoint does not claim
that every previously stored legacy key has been erased. HTTP development
origins remain supported; this is not a new mandatory-TLS or PKCE policy.

Failed or canceled authorization returns an editable sign-in form. Router
cleanup removes callback parameters while preserving unrelated query state.
Effect replay cannot exchange a one-use code twice. Provider buttons prevent
duplicate requests and display recoverable failures.

Login and registration wait for instance discovery before selecting their
workflow. Nostr modal opening and navigation occur in a one-shot effect instead
of timers created during render. An outstanding MFA challenge retains priority.
Provider entries have stable keys and accessible button labels.

## Deliberately preserved behavior

Provider count does not prove that local password or LDAP authentication is
disabled. The native backend has no demonstrated authoritative metadata contract
for Forgejo's internal-sign-in switch. One or several providers therefore remain
choices alongside password sign-in, rather than triggering an inferred redirect.

The existing token registration, account verification and account-selection
order is retained. Verification failure does not select an account. Backend
callback URI authorization checks are not loosened or bypassed.

## Qualification and remaining work

- Exactly six required test files pass 63 cases with no skips: 59 new cases and
  four existing login/registration controls.
- Strict scoped ESLint passes all 13 changed TypeScript/TSX owners, including
  unused-disable diagnostics treated as errors.
- The initial run found a real malformed explicit-URL fallback. Its repair is
  covered by a regression case. Redux constants and asynchronous router settling
  were corrected in the new test harness rather than bypassing production checks.
- Session and thunk tests isolate storage, HTTP and navigation. Page/form tests
  exercise real components and router transitions with transport/capability
  controls. These are not complete foreign-provider browser wire tests.
- Full type checking, consolidated release tests/builds, provider registration
  callbacks, all-page browser/backend soaks and rolling HA deployment remain open.
- The existing source and dependency tree was reused with at most two Vitest
  workers. No full backup, clone, new build tree or production content mutation
  was required.

The state requirement follows [OAuth 2.0 CSRF guidance](https://datatracker.ietf.org/doc/html/rfc6749#section-10.12).
Compatible remote servers echo client state as documented by
[Mastodon's OAuth endpoints](https://docs.joinmastodon.org/methods/oauth/).
