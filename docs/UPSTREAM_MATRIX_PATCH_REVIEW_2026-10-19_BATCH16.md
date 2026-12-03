# Federation matrix patch review, batch 16

Date: 2026-10-19

Project: Lemmy (`LemmyNet/lemmy`)

The GitHub API reported main-branch head
`fc640cf86a130bc897d83dbd06d84c3c7d9b16e3` on 2026-10-14. This batch
screened the 12 newest commit subjects and patch-reviewed two implementation
commits. It is not a review of all Lemmy commits in 2026.

## Patch-reviewed commits

- `75c14a94fe4aaad58d534491ab488b983b49f48b`, prevent caching of private RSS
  feeds. Lemmy marks the authenticated front, notification, and moderation-log
  responses `Cache-Control: private`, while public community/user feeds remain
  cacheable. This is correct for its authenticated feed routes. No matching
  private authenticated RSS response was established in the local route scan,
  so changing local feed headers without identifying such a route would be
  speculative. Revisit if a private RSS endpoint is confirmed.
- `19f07f0d0e826137fe1cfee7850b85f0863a2516`, harden image downloading. Lemmy
  percent-encodes filenames before constructing pict-rs paths and rejects
  non-HTTP(S) proxy targets. Local media-proxy code already requires HTTP(S),
  validates public remote hosts, excludes local and whitelisted URLs from
  proxying, validates nested proxy targets, signs proxy URLs, and encodes legacy
  filenames. No additional code change selected.

## Disposition

Two implementation commits received patch-level review; no source change was
selected. The image boundary is covered by the existing Unfathomably media
proxy design. The RSS privacy change remains deferred pending a concrete
authenticated local feed route. No test or deployment was performed for this
audit-only batch.

Primary sources:

- https://github.com/LemmyNet/lemmy/commits/main
- https://github.com/LemmyNet/lemmy/commit/75c14a94fe4aaad58d534491ab488b983b49f48b
- https://github.com/LemmyNet/lemmy/commit/19f07f0d0e826137fe1cfee7850b85f0863a2516

<!-- end of batch 16 -->
