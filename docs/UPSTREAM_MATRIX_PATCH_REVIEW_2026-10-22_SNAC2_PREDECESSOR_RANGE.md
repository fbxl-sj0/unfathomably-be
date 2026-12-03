# snac2 exact predecessor range review (2026-10-22)

- Repository: https://codeberg.org/grunfink/snac2
- Branch: `master`
- Previous matrix head: `0c4f33b24c41fe38a5fb8ace5f72faac36577590`
- Reviewed head: `b987757ecfdba0346a4f3b80c6f19175ead8d916`
- Codeberg compare API reports six commits in this exact range.

## Exact dispositions

- `a15da19cd0f91160e5ea8f620f03f8872db4c349`: adds extraction of direct `Link` attachments whose `mediaType` is `video/mp4`.
- `7d3f1508cf50ea207f4a51ccbf667987d755d670`: guards the new path by requiring `href` to be a string.
- `83987aa49af9fa461439904b6d781c11bf8b7856`: version-only change to `2.97-dev`.
- `406e35f00fdbb722fa1198efcf73bc8d304efc03`: documentation change describing snac's `RE:` quote convention.
- `7c36898eb20484149627fd31bd8b05aebad342d9`: allows an optional space after `RE:` when parsing an author's own post URL as a quote.
- `b987757ecfdba0346a4f3b80c6f19175ead8d916`: removes the direct `video/mp4` Link attachment special case as a regression.

## Local comparison

- Existing Unfathomably PeerTube fixtures cover `Video` attachments whose `url` is an array containing `Link` entries with `video/mp4` media type, including multiple resolution/streaming URL shapes. They are in `test/pleroma/web/activity_pub/transmogrifier/video_handling_test.exs` and `note_handling_test.exs`.
- snac2's added direct-Link conversion was explicitly reverted in the reviewed head. The stable local Video-with-Link representation already has regression fixtures; no direct-Link rule is copied without a concrete remote payload proving the additional shape is needed.
- `RE:` is a snac-specific text convention, not an ActivityPub wire behavior. Unfathomably already exposes quote posting through its native quote workflow, so the parser convention is not a compatible backend change.

## Result

The full six-commit predecessor range is reviewed and joined to the `master` head. No source, test, or changelog change was selected. Tests were inspected but not run.