# Hubzilla malformed audience-member review

Date: 2026-10-24

## Upstream finding

Hubzilla Addons head `d8d774098c61af126df4d29564555033b6749a23` skips
non-string members while processing an incoming ActivityPub `to` list. This is
useful resilience for malformed inputs, but a string-only filter would discard
valid embedded ActivityPub recipient objects.

## Local disposition

Unfathomably already normalizes recipient values before casting: arrays are
processed member-by-member, strings are retained, embedded `id` and `href`
references are retained, and unsupported values are ignored. Added a focused
regression to
`test/pleroma/web/activity_pub/object_validators/common_fixes_test.exs` proving
that malformed scalar members do not displace valid embedded recipients.

No runtime source change was warranted. The new regression has not been run,
and this receipt does not alter the frozen matrix CSV or claim production
qualification.
