# Iceshrimp.js Current-Head Review

Reviewed the official `dev` history through `2ef3087f044bae201ed7ecc3cae75c8bc3c7e5d9`
(`Release: v2026.5.5`). The previous checkpoint's `1aac2e5b...` item was a
release-only commit; the repository API showed the newer current head and the
intervening code changes.

## Applied

- `fdc3a3fa1c400206372aa3c8b4dddb2087d56f5c` adds 10-per-hour IP limits to
  password-reset completion, pending-signup completion, and email verification.
  Unfathomably now rate-limits password-reset completion and email-confirmation
  links using separate buckets under its existing policies. Anonymous account
  creation already has the IP-keyed `app_account_creation` limiter.
- `ba0afc5bacfc4d80a830fdfd38af097b5139e5b5` XML escaping is repaired in the
  local XML builder with a regression case; see
  `UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_ICESHRIMP_XML_ESCAPING.md`.
- `3f8e0b781ba00b1b024cb0b8b70e9bc41526441d` blocked-party notification
  suppression was already implemented in the preceding local batch.

## Covered or Not Portable

- `69e727e0cbbb29bb973ebc08cdcf96018e1d0885` requires admin permission for
  Iceshrimp admin endpoints. Local admin APIs require both the appropriate
  scoped admin token and an active admin account, with regression coverage.
- `830f0217526b743f1d3286cc5fa9f4c4a88f3379` guards missing users on admin
  routes. The local admin plug rejects missing and inactive users.
- `544c6e46d9b72ba202e9b5ef7f5401bfb465edc8` permits 64 MP images; the local
  upload pipeline already caps image area at 40 MP and each axis at 16,384.
- `f22df880eac5a5b676d366dc559b77c1784c50ec` proposes CSP changes that are
  more permissive than the local policy, so they are not copied.
- `fb5267d24e6ce2c938395cb703be5092b200f163` restricts the Iceshrimp RSS
  widget's URL scheme. The local FE has no equivalent RSS widget surface.
- `e2efbd6124a52068c5b6ab4c7b4448c89901da39` removes request headers from
  Iceshrimp's sign-in-history records. The local BE has no equivalent
  header-bearing sign-in-history model to migrate.
- `6caed7e93575e3d16db52a32982a8d8a139a8989` and
  `7781ecd34d3dafcc2f31d909df9b300e2bf206a3` concern WebAuthn credential
  management and authenticator validation. The local BE has no passkey or
  WebAuthn endpoint; this is not a safe partial port into its TOTP flow.
- `c24a65dd7279666fdf657e2f5bc6488ae9c41cdc` prevents private Pages and Clips
  from being server-rendered publicly. Local StaticFE checks public visibility
  before rendering a notice and has regression coverage for local and cached
  remote private posts.
- `6f0d39c23d45d54b5cbcd4471f4211343bac3531` replaces weak random strings.
  Local security-sensitive identifiers use the centralized
  `Pleroma.Crypto.Random`, backed by `:crypto.strong_rand_bytes`.
- `89e666506e82bdff47d104794476dffd970e984f` fixes a Node preload path, and
  `f279120128f7d58f18de9b887e92db584512d6ce` adds an SDK build stub. Neither
  changes a transferable BE behavior here.
- `88c710b8a747` is dead-code removal and has no independent behavior to port.

## Still Open

- `813af67eb876f2457ad57e32bb83245789d71afb` restricts Iceshrimp's Bull
  dashboard to admins. The local Oban dashboard route's exact authorization
  mapping still needs an explicit route-level disposition.
- `382a546f1a6d905fbe663538d374ea6459ac8fb1` rejects compromised eMudhra CA
  public keys in Node's TLS trust path. The local BE delegates verification to
  OTP HTTP adapters and operator-selected/system CA bundles; adding a global
  certificate-chain hook without proving the deployed trust exposure risks
  breaking legitimate federation. Next action: establish whether those keys
  remain trusted by the deployed CA sources, then choose a transport-native
  mitigation if needed.

The current-head review is therefore not fully closed. The source changes from
this pass remain unqualified until the focused tests and release checks run.
