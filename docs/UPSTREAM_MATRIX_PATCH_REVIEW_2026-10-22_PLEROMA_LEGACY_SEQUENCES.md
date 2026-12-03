# Pleroma current-head patch review: legacy ID sequences

- Repository: `pleroma/pleroma`, branch `develop`.
- Reviewed merge SHA: `256c493ec6935ccc9994d3c3b1126cba779bce12` (PR #7969).
- Exact migration blob reviewed: `priv/repo/migrations/20260824214955_delete_legacy_id_sequences.exs`, blob `bad9d5f7a1b00382ff4ccf17e73ca506ea6e5bba`.
- Upstream removes `activities_id_seq`, `chats_id_seq`, and `users_id_seq` with `DROP SEQUENCE IF EXISTS` and no `CASCADE`.
- Local migrations already converted activities and users from serial integer IDs to FlakeIds while dropping their ID defaults; the chat conversion likewise drops its ID default. The current Activity, Chat, and User schemas use `FlakeId.Ecto.CompatType`. A source/migration search found no remaining references to these sequence names or `nextval`.
- Ported as `20261022200000_delete_legacy_id_sequences.exs`. The statements remain non-cascading, so unexpected dependent objects are not automatically removed. This is catalog cleanup only; it does not shrink stored activity/object data or meaningfully reduce database size.
- Qualification and deployment: not performed. No database migration was run in this review.

# end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-22_PLEROMA_LEGACY_SEQUENCES.md
