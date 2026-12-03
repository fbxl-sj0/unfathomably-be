# Native account and public-operation boundaries

Four retained primaries were compared in full:

- Mastodon `0d413257191e343a313c5e74c203bd9a87a1bf2d`: normalize email
  discriminators before counting authentication and recovery requests.
- Pixelfed `7575b314e3dba865d8003aa4908ea1b0df14615b`: make generated OIDC
  usernames satisfy Pixelfed's own separator restriction.
- Mastodon `f109aef701f2fb2222e3cfcf8309ee7aae2f543f`: enforce an existing
  SSO-only signup policy at the ordinary account-creation API as well.
- Discourse `0d59d37189913b2d7b742dbe3b7360119ec2cffd`: expose only public
  timer operations instead of the complete internal timer enum.

## What transfers, and what does not

Native parameter buckets already trim and lowercase selected values and hash
parameter-only identities. Their protection nevertheless tried to format a
client IP which it never used. That dependency is removed. The focused tests
cover normalization, distinct identities, absent proxy metadata and hashed
keys. The password-reset route still has its existing IP budget; this repair
does not invent a new account-target budget or change email lookup semantics.

Unfathomably's configured extended nickname policy permits multiple
underscores. Its strict policy rejects them through a normal changeset. Neither
mode is replaced by Pixelfed's single-separator rule or automatic character
stripping. Following the provider workflow did expose native persistence
problems: first-contact callbacks could race, and user insertion was separate
from provider binding. Discovery now resolves the committed provider/UID row;
provisioning locks that row and commits account insertion and binding together.
Retries return the established account, not a second account. Structured form
values reach normal changeset validation rather than `String.Chars` exceptions.

Native OAuth provider configuration enables additional authentication methods;
it does not advertise Mastodon's `SSO_ACCOUNT_SIGN_UP` exclusive-signup policy.
Ordinary signup follows `registrations_open` and the existing invitation
transaction. This comparison does not claim that enabling OAuth providers
automatically disables local registration or local credentials.

Native scheduled posts are user-owned and updates can change only
`scheduled_at`, not arbitrary job operations, post parameters or the owner.
Lookup now bounds numeric IDs before Ecto/PostgreSQL query encoding, returning
not found for malformed and out-of-range route values.

## Qualification scope

The new suites define sixteen provider lifecycle cases, nine scheduled lookup
and operation-boundary cases, and seven parameter-counter cases. Two provider
races use separate committed PostgreSQL connections. A private test-only
constraint failure verifies rollback between user insertion and provider
binding. Test results are recorded separately, not inferred from this document.

Real provider callback/session authentication, concurrent account deletion,
distributed HA rate budgets, scheduled quota races, consolidated release
qualification, deployment and browser/backend soak remain separate gates.

<!-- end of UPSTREAM_MATRIX_NATIVE_ACCOUNT_BOUNDARIES_2026-10-07.md -->
