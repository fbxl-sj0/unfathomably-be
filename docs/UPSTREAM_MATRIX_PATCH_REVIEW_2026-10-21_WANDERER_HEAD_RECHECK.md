# Wanderer exact-head recheck - 2026-10-21

## Current branch head

- Repository: `open-wanderer/wanderer`, branch `dev`.
- Live GitHub commits API returned `298d3369354862d96bd1f769880a047ca90e2b2e`,
  dated 2026-10-17, subject `fix(notification): show notifications year-round
  (#1384)`.
- The previous head manifest already records this exact SHA and its patch
  disposition: Wanderer had incorrectly limited notifications to items created
  during the current month. The canonical FE request has no month cutoff, so no
  corresponding fix is needed.

## Security fixes in the preceding v0.21.0 release batch

The release commit `a93566bcd055e5a0a2c2a849cad2f6544fb8f579` contains security
fixes merged in PR #1205. These are useful independent checks, but that release
commit is not the current branch head:

- Unauthorized ActivityPub Deletes are rejected locally by
  `DeleteValidator` authority checks. Existing `delete_validation_test.exs`,
  `delete_privilege_test.exs`, and `origin_authority_test.exs` cover attempts
  to delete another actor's objects and the separation of account and message
  moderation privileges.
- IPv6 transition and translation addresses are handled by
  `Pleroma.HTTP.PublicAddress`; tests explicitly reject IPv4-compatible
  `::7f00:1`, mapped/translated private destinations, NAT64, 6to4, and Teredo.
- The BE does not use the client-supplied `X-Forwarded-Path` header for inbox
  routing or signature context; a repository search found no such reference.
- The collection/Create author-binding changes have no direct PocketBase rule
  equivalent here. Local ActivityPub validation and authorization remain the
  relevant trust boundary; no code was copied from Wanderer's database rules.

## Disposition

The current-head notification fix and the reviewed release security invariants
are either already present with regression coverage or specific to Wanderer's
PocketBase proxy. No BE or FE source change is indicated by this head recheck.
This closes only the Wanderer exact-head reconciliation; it does not close the
other matrix refs or the separate historical commit and API/UI queues.
