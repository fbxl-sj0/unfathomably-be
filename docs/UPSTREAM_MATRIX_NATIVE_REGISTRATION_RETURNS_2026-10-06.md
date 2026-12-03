# Registration outcomes and sensitive return paths

This checkpoint completes native owner comparisons for three retained peer
commits. It does not complete consolidated release qualification or deployment.

## Discourse: inactive signup confirmation

Discourse `028d988548c467305acd5d397f5012a799cc6a22` does not redirect an
inactive signup as though it were an active account.

The native backend account-creation controller already returns explicit
`missing_confirmed_email`, `awaiting_approval`, or `manual_login_required`
identifiers when an account was created but no user token can be issued. The
frontend formerly treated every successful creation body as a token and started
onboarding before verifying the account.

The registration action now classifies the concrete response. Pending outcomes
do not enter token-based authentication. A real token is retained, but receiving
it does not imply activation. The form preserves confirmation and approval
policy for compatible token-issuing backends and handles actual server outcomes
even when previously fetched policy metadata differs.

Onboarding and home navigation require successful account verification. A
forbidden verification or resolved legacy waitlist error presents accepted-account
instructions rather than onboarding or repeating account creation. Empty error
fields do not misclassify ordinary verified accounts. Unknown or malformed
responses produce actionable failure without granting login state.

Completion instructions remain visible after the confirmation modal closes and
provide a local sign-in link. Synchronous duplicate submissions cannot create
two accounts. Registration parameters are copied rather than mutating callers.

[Mastodon's registration contract](https://docs.joinmastodon.org/methods/accounts/#create)
also distinguishes receiving an account token from completing email confirmation.
The repair does not infer activation rules from a software name.

## Pixelfed: sensitive-action reauthentication

Pixelfed `38bc6dde199caded7ab42cebe429c8b4b0acff85` handles its password
confirmation HTTP 423 workflow and retains a same-origin return destination.

Native email, password and account-move APIs instead submit the current password
with the operation. Their forms already provide failure feedback and do not
redirect to an unadvertised server password-confirmation endpoint. That foreign
cookie-based workflow is not copied or assumed to be available.

The shared native return-path helper did need repair: it decoded cached input
without exception handling and accepted arbitrary destinations. It now bounds
input, rejects absolute/off-site and ambiguous paths, rejects control characters
and path backslashes, validates normalized origin/path, and consumes state before
decoding. Valid local queries and fragments are retained. Storage denial falls
back safely instead of making optional navigation retention a sign-in dependency.

The owner comparison also found three sensitive request clients constructed
after request dispatch. Synchronous subscribers could change the active account
before credentials were bound. Password, email and move requests now capture
their client before dispatch, as account deletion already does. Server password
checks and existing legacy HTTP 200 error handling remain unchanged.

This proves request-client ownership, not the complete asynchronous account-switch
and UI/toast/result ownership workflow; those browser/cache checks remain required.

## Pixelfed: disabled or zero per-account storage quota

Pixelfed `aef033f37406120dddeca60cc2a021ea453f8b3a` avoids dividing by a
zero per-account media quota and avoids calculating quota statistics when disabled.

The native account schema and current frontend have no equivalent per-account
storage-quota summary. Targeted feature/schema searches found only server-info
comments and tests explicitly rejecting unsupported quota claims, not a quota
calculation. This item is platform-local, not an invented native quota feature.
Per-file upload limits and browser caches are different responsibilities.

## Qualification and limits

- Exactly 11 required files pass 154 tests: 91 new cases and all 63 prior
  authentication controls. No required cases are skipped or duplicate-named.
- Strict scoped ESLint passes 11 changed owners with unused-disable diagnostics
  treated as errors.
- The tests include the real registration form, thunk, account-creation action
  and response classification with isolated HTTP/captcha/capability controls.
- Storage-failure tests assert that the actual storage method was intercepted
  and that failed writes did not retain data. Prototype-only mocks were corrected.
- Router observers do not impersonate live-region status content, and callback
  cleanup checks wait for router updates instead of assuming synchronous rendering.
- The previous checkpoint's three repair records are corrected with explicit
  staged/scoped statuses and accurate regression counts. The recorder now rejects
  incomplete finding records before modifying authoritative audit files.
- No backend runtime policy, production account/content, dependency set or live
  service was changed. Existing source and dependency caches were reused with
  at most two test workers; no full backup, clone or new build tree was created.
- Full types, consolidated tests/builds/security and matrix gates, real foreign
  registration/provider flows, HA rollout and every-page browser/backend soak
  remain mandatory. The overall goal remains active.
