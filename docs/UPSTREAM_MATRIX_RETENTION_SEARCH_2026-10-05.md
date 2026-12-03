# Native retention and search lifecycle comparison

Six fixed primary commits were compared with the native implementation.

| Project / commit | Native decision |
| --- | --- |
| Discourse `9fc94d9d09c6ad17b156e60708322f790789f47c` | Native notification dismissal uses one relational bulk delete, not a loaded through-association traversal. Preserve unrelated notifications in regression coverage. |
| Discourse `6a735fdc475429ee32dac5945c2610902d74506d` | Object reply lookup and chat reference lookup already have expression/leading-key indexes. Test their presence instead of adding redundant indexes. |
| Pixelfed `227174bd626b2d9a766ca03d3b82b539305dfd76` | PHP model-name morph aliases do not exist in native notification/chat foreign keys. Verify typed cleanup does not touch unrelated links. |
| NeoDB `386c79a6812fa235d30ee8c22b6970f98cad3b6d` | Remove a previous Meilisearch document when current object visibility, content, type or discovery preference invalidates it. Preserve failure propagation. Native search has no credited-people index to rebuild. |
| Mitra `36617bff64cf1eda63a4e2fcc5d875e68e65eb8b` | Protect remote authors with stored activity and actors referenced by live resource authority, not only local registrations or cached post counts. |
| Mitra `839afa8ae76a925a94f0feed206c48eeb50186b9` | Exercise nonempty remote retention alongside genuinely empty cleanup candidates. |

## Maintenance boundaries

- A compact, concurrent GIN index covers `actor`, `attributedTo`, `owner` and
  `audience`, excluding Tombstones. It does not index the entire object payload.
- Scalar, array and embedded `id` references share the same retention meaning.
- Candidate selection skips referenced profiles so protected entries do not
  starve the bounded batch. A late check handles content arriving after selection.
- This is not a claim of serializable coordination with every concurrent writer.
- Existing local follow, notification, bookmark and interaction guards remain.
- No production content, social action, media migration or account cleanup is
  performed as a test. Global qualification and HA deployment remain pending.

<!-- end of UPSTREAM_MATRIX_RETENTION_SEARCH_2026-10-05.md -->
