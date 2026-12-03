# Manyfold Alternate-Link Patch Review

Review date: 2026-10-21

## Scope

- `45e6ecdcdc886ac0a99daabd92c5db481bd8b061`: adds `rel="alternate"`
  ActivityPub links to collection, creator, and model pages.
- `cc1e5d1536b28d9ce901c281c535929063708884`: removes an explicit
  `CGI.escapeHTML` call around the ActivityPub media type before passing it to
  Rails' `tag.link` helper. The helper already escapes attribute values, so the
  previous form double-escaped entities.

The source changes are visible in the [profile alternate-link commit](https://github.com/manyfold3d/manyfold/commit/45e6ecdcdc886ac0a99daabd92c5db481bd8b061)
and the [attribute-escaping correction](https://github.com/manyfold3d/manyfold/commit/cc1e5d1536b28d9ce901c281c535929063708884).

## Comparison and disposition

The profile-discovery behavior is already represented by Unfathomably's shared
ActivityPub metadata provider, which emits both `application/activity+json`
and ActivityStreams-profiled `application/ld+json` alternate links. The
provider tests assert the unescaped MIME-type values passed to the HTML tag
builder. The Manyfold escaping bug has no direct local equivalent: the
Unfathomably provider supplies ordinary strings and does not pre-escape the
attribute before Phoenix HTML rendering.

Disposition: already covered; no source change selected. The exact patch
comparison was limited to the alternate-link commits above, not the full
84-commit Manyfold window.

<!-- end of UPSTREAM_MATRIX_PATCH_REVIEW_2026-10-21_MANYFOLD_ALTERNATE_LINKS.md -->
