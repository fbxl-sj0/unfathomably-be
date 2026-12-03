# Upstream Matrix Patch Review, 2026-10-19, Batch 13

## BookWyrm

- Reviewed BookWyrm PR #4057 (`bd4db2a`), which removes disabled accounts from
  follower and following lists. Unfathomably's shared user query applied the
  dormant-remote filter but did not exclude accounts whose `is_active` flag is
  false. Added that filter to both relationship-list query forms and added
  focused regression coverage.
- Reviewed PR #4054's blocked-book thread filtering. Its behavior is specific
  to BookWyrm's per-book blocking model; no equivalent change was made without
  establishing a matching Unfathomably policy surface.

## NeoDB and Takahē

- Reviewed NeoDB's October 7 security hardening and October 12 signed actor
  refresh. The incoming object Update validator already rejects new ownership
  claims and remote updates to locally owned objects; its tests also cover
  stable multi-actor ownership used by PeerTube. Actor-profile Update handling
  repeats its ownership check at the mutation boundary. The signed migration
  refresh is specific to NeoDB's account-migration path and was not generalized
  to ordinary actor refreshes.
- NeoDB's avatar and media-proxy safeguards overlap with Unfathomably's bounded
  public-only remote-document transport. No duplicate fetch path was added.

## Manyfold

- Reviewed the October 14 ActivityPub alternate-link fixes. Unfathomably's
  metadata provider emits the ActivityPub MIME types as normal attribute values
  and relies on the HTML serializer for escaping; it does not manually escape
  the MIME type, so the double-escaping defect does not apply.

## Forgejo

- Rechecked the SSRF and redirect-hardening lessons against the signed inbox
  publisher. Outbound deliveries already disable redirect middleware and
  adapter redirect following while retaining public-address checks. A focused
  regression case for signed inbox redirects is present; it was not run in this
  audit batch.

## Qualification status

- The BookWyrm inactive-relationship filter is implemented in the canonical BE
  source. The focused test command was attempted but did not reach assertions:
  after a temporary drive mapping avoided Erlang.mk path recursion, the
  `majic` dependency failed compiling `priv/libmagic_port` under the available
  Windows toolchain. The temporary drive mapping was removed.
- No FE changes, deployment, or migration-control operations were made.
