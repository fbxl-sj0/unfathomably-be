# Bonfire federator follow-up: group Update delivery

Reviewed repository: `bonfire-networks/bonfire_federate_activitypub`

Reviewed commit: `b76e383f2826e897e46e06826c46743395dc9b8d`

This is a follow-up review of Bonfire's supporting federator package, not the
matrix's `bonfire-app` ref. The canonical matrix reconciliation identifies
`bonfire-app` commit `72e45a2c5e8602558b2d807479b7a34fd401e999` as changelog-only.
The federator-package finding below is useful architectural evidence but is
excluded from the 53-ref matrix count.

The commit makes group membership delivery more complete for edits and other
group activities. Its recipient logic adds remote group followers to hidden
delivery recipients for edits, updates, and deletes, while its incoming and
outgoing adapters announce accepted group activities without announcing an
activity that the group rejected. It also checks the group before an operation
that may delete the underlying object.

The corresponding Unfathomably gap was narrower: `GroupUpdateFanout` sent the
author's original Update directly only for capability-matched Events and
Videos. Discussion objects depended on a group Announce alone. Some peers
require the original author's Update to apply an edit. The fanout now directly
delivers other public group Update objects to the group's external followers,
keeps follower actor IDs out of the serialized `to`, `cc`, and `bcc` fields,
and preserves the existing group Announce. Event and Video routing remains
unchanged.

Regression coverage was added for a Note Update delivered to two followers on
one shared inbox, including assertions that those follower IDs are not exposed
in the ActivityStreams recipient fields. The focused test did not reach its
assertions: the first launch lacked Unix `uname`; after adding the installed
MSYS2 utilities to PATH, Mix stopped on a pre-existing `eblurhash` lock/dependency
mismatch and recommended `mix deps.get`. No dependency update was attempted.
This change remains unqualified and is not deployed.

Historical CSV disposition and later BE follow-up receipts were not modified.
