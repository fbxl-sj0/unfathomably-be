# Federation matrix audit batch 61 - 2026-10-19

## Owncast source reconciliation

The canonical Owncast source is `owncast/owncast:0.3.0`. The previously stated
`0.25` was an erroneous shorthand, not a competing source tree or release
target. Keep the canonical backend, smoke references, and matrix attribution on
the `0.3.0` source. This closes the Owncast source-identity question.

## Discourse RSS CDATA hardening

- Reviewed upstream Discourse commit
  `821e9e2f9f94483a3be8d1e077cde0fd94970479`.
- Disposition: local RSS serialization already splits the CDATA terminator
  `]]>` safely. Added endpoint-level coverage using hostile post content that
  attempts to append a forged RSS item, complementing the existing helper test.
- No production behavior change is required. This is a test-only backend batch;
  it does not require FE synchronization or a live deployment.

## Related source reviews

- BookWyrm commit `67adbe9d5a98f271975753a6f38fdc6624cda7bb`: local catalogue
  records and visibility-filtered editor attribution already cover the
  `last_edited_by` behavior; no duplicate implementation selected.
- WriteFreely commit `5d1bc057e86aafb6888bf301376b46ea5e0620e7`: public-address
  validation already runs before requests and redirects, pins the validated
  destination, and covers IPv4-embedded IPv6 cases; no additional transport
  change selected.
- PeerTube retry-order and playlist-discovery changes are specific to its
  internal import/custom-embed flows; existing local timestamps and native
  playlist discovery cover the applicable behavior.
- Flohmarkt's reviewed commits concern its own listing templates, update
  notifications, and setup UI; no demonstrated local protocol defect selected.

## Qualification state

The added endpoint test has not yet been run in this audit batch. The broader
matrix audit remains in progress; this record does not claim full matrix
coverage or deployment.

## PeerTube transaction-consistency patch

- Reviewed upstream commit `d384412981cda9b5a715b0a224a4706ec5ab4746`.
- Its Sequelize-specific transaction wrapper restores mutable model instances after rollback and gates callbacks on successful commit.
- Local Ecto structs are immutable. `Pleroma.Repo.transact/2` already owns an outer-transaction callback journal and only flushes it for `{:ok, _}` results; cache callbacks run before stream publication.
- Existing `RepoStreamCommitTest` and `RepoCacheCommitTest` cover rollback, exceptions, nested transactions, failed `Ecto.Multi`, and callback failures.
- Disposition: no additional port selected. The upstream model-instance snapshot logic does not apply to Ecto structs. This source comparison was not runtime-tested in this batch.

## Bonfire repositories: current-head patch review

Reviewed current heads from the official `bonfire-networks` repositories on 2026-10-19:

- `activity_pub` `1ca5a77259cd6ccbf3670c732de27212519d21a2`: added host-controlled count-only collection responses and avoids sending group `Block`/`Undo Block` to the human moderator's followers. Local follower roster/count privacy existed; this batch now returns a privacy-safe count-only ActivityPub page for hidden lists with no pagination links. Local group bans do not address the moderator's follower collection, while group Announces still target group followers; added recipient-boundary assertions for ban and unban.
- `bonfire_social` `79359e9eb9631d98f03aa371a2e8f05edb945d66`: scoped pin/unpin authorization. The local Mastodon-compatible pin endpoint is personal-profile-only and verifies status ownership; it does not expose Bonfire-style thread/group pin scopes. No compatible feature to port in this batch.
- `bonfire_social` `70ad65ac40e5aa179cd6d339a293fee6602f176c`: benchmark/test-only changes; no runtime behavior.
- `bonfire_valueflows` `95039de2a043a80bd68ed2ef0c2b31bee8427599`: partial Intent updates now preserve omitted provider/receiver assignments. Local ValueFlows handling creates FEP-0837 marketplace proposals and validates private responses, but has no assignment-edit operation; no direct port selected.
- `bonfire-app` heads `b76a51b8fbc8003eebb2ed0f68c057ad08ec0597` and `3b1b4f2ffead84e09ddfe042327b4a316710f629` update release metadata, dependencies and translations; no applicable runtime change selected.

Added recipient-boundary coverage to `test/pleroma/web/activity_pub/group_moderation_test.exs`. Focused tests and full qualification remain pending; this test-only change was not deployed.
