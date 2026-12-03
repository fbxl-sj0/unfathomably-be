# Mastodon patch review: composer initial text

- Repository: `mastodon/mastodon`
- Commit: `caef1b44416e6ae0ffd91cff10b3d37359178402`
- Subject: Don't show discard modal if composer isn't changed
- Upstream time: 2026-10-21 12:37:12 UTC
- Disposition: applicable; adapted in Unfathomably FE.

Mastodon records the text present when a compose session opens and compares the
current text to that baseline. This avoids a discard prompt when a reply or
quote was prefilled but never edited. Unfathomably had two relevant dismissal
guards, in the compose modal and shared modal root, both of which treated any
non-empty serialized editor state as unsaved content.

The FE now snapshots the compose draft's synchronized plain text when the modal
mounts. Both guards use that per-draft baseline, while spoiler text, media, and
poll content continue to trigger the existing confirmation. This is an
adaptation of the behavioral fix, not a port of Mastodon's composer refactor.

Focused qualification is pending. No backend behavior or production deployment
is included in this review.
