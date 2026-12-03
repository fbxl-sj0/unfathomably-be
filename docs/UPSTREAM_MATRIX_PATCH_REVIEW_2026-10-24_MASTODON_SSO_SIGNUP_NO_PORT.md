# Mastodon current-head review: SSO registration endpoint guard

Date reviewed: 2026-10-24

## Upstream finding

- Mastodon PR #40681, merged 2026-09-24: when SSO_ACCOUNT_SIGN_UP redirects registration to an external service, POST /api/v1/accounts must not remain available as a second account-creation path.
- Official review: https://github.com/mastodon/mastodon/pull/40681

## Local disposition

No direct port. A targeted search of the canonical BE source configuration found no SSO_ACCOUNT_SIGN_UP setting or external registration URL setting. This Mastodon-specific guard has no matching local configuration mode to protect. Do not introduce the Mastodon environment variable or alter ordinary registration behavior as part of this commit review.

No source or changelog change was made. This disposition is recorded independently; the existing Mastodon current-head receipt was not modified, and no CSV row/hash join is claimed.