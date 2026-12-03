# Upstream matrix patch review: current heads, batch G

Date: 2026-10-22

## Reviewed current heads

- Manyfold `fb51c47f09d050380f64185843f4a46764e524e0`: selects the official
  F3D edge/testing package in its container image. This is packaging-specific
  and has no direct backend or frontend change for Unfathomably.
- Takahē `d45f22c9c2f5e4feec9f9692c36b8385d51ec981`: the repository head is
  dated 2024-08-28 and changes Python environment setup. No current federation
  patch was available at this head.
- ForgeFed `1d78dce2b483ba292fe7ee1de6732c0105f95914`: a documentation typo
  fix in the Actor Programming blog, with no implementation change to port.
- Flohmarkt `87ac2c47de3eb2152b48bad1cb87e8b259c3d446`: keeps the tag-cloud
  element present when an item has no tags, so client-side tag insertion has
  a stable DOM target. Unfathomably's marketplace panel renders returned tags
  as static listing content and has no matching insertion behavior.
- Castling.club `9425d14be5c78941fbb4d5efecda6ee4dff34eb9`: dependency and
  build-environment updates only.
- Wanderer `decc55787ba063216bc5068bc1c525c8c0dfd826`, release v0.21.1:
  includes remote-rich-text sanitization, ownership checks on shared records,
  private-trail comment delivery restrictions, ActivityPub attachment shape
  normalization, and several indexing, OAuth, and federation reliability
  fixes. Unfathomably already normalizes scalar/list attachments with
  `List.wrap`, scrubs incoming post content, and validates reply audience
  scope. The remote-user changeset did not sanitize standard actor `bio`
  before storage, so it now applies the configured HTML scrubber while
  retaining original input for configured length validation.

## Qualification status

- Added a focused remote-bio sanitizer regression case. It has not been run in
  this batch.
- No FE changes, builds, deployments, or live federation tests were needed
  for these commit findings.
