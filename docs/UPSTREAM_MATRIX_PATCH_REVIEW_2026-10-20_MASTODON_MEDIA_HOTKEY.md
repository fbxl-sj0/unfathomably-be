# Mastodon current-head review: media hotkey crash

## Upstream change

- Queried the official Mastodon GitHub commits API on 2026-10-20. Current
  `main` head: `ff9c250ca6fa7acdf73330f8824c4f9b35d89582`,
  `Status redesign: Fix crash when using media hotkey`.
- The change reads media attachments from the current status store entry,
  derives the optional language safely, and returns when the status ID or
  media attachment is unavailable.

## Unfathomably FE disposition

- The canonical FE's standard and pure status hotkey handlers read attachment
  state directly and dereference it before checking that the status and
  attachment still exist.
- Both handlers now safely return when status/media state is unavailable. The
  existing video and image modal payloads are unchanged when an attachment is
  present.
- The FE changelog records the repair. No backend change was needed.

## Qualification and matrix accounting

- This is one exact current-head disposition, not a completed Mastodon lane or
  an increment to an unreconciled matrix-wide count.
- The current-head source record has 50 concrete results; microblog.pub's
  authoritative SourceHut head remains unresolved. Patch dispositions for the
  wider 51 source-backed lanes are not joined to a trustworthy global total.
- No tests, build, lint, deployment, or live verification were run. The FE
  change is implemented but unverified.
