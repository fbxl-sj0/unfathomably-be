# Federation matrix patch review: Mastodon (batch 62)

- Reviewed Mastodon's current UI patches for optional attachment metadata,
  close-tab draft warnings, and Shift-click quick boost.
- `5204e8ab940f870dbf13863ee92c48febfc4eedb`: status redesign now tolerates
  absent attachment metadata. The FE schema and normalizer already provide a
  safe metadata object for supported attachments; the current batch adds
  regression coverage for missing metadata on image, video, GIFV, and audio.
  That test and its FE changelog entry are present but have not been run here.
- `c9f4bb23ea528f7613adb81356848a22a60af0ea`: Mastodon warns before closing a
  tab when composer state changed, including an upload request. Do not port the
  warning verbatim: Unfathomably persists and restores drafts, so the upstream
  "draft will be lost" message would be inaccurate. Revisit only if a concrete
  unsaved-state window is demonstrated in this FE's draft lifecycle.
- `afdbc45ad4f3f29dec476855f751c1f0c16359e6`: Shift-click quick boost is
  already implemented in the FE action bars; no duplicate behavior added.
- This batch made no additional runtime changes. FE regression tests and full
  matrix qualification remain pending; no deployment is claimed.
